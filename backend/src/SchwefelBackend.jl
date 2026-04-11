module SchwefelBackend

using Dates
using HTTP
using JSON3
using Random

export handle_request, optimize_algorithm, resolve_params, schwefel, start_server

const DOMAIN_MIN = -500.0
const DOMAIN_MAX = 500.0
const REFERENCE_X = 420.9687
const REFERENCE_Y = 420.9687
const REFERENCE_VALUE = 837.9658

struct ValidationError <: Exception
    message::String
end

Base.showerror(io::IO, err::ValidationError) = print(io, err.message)

schwefel(point::AbstractVector{<:Real}) = sum(value * sin(sqrt(abs(value))) for value in point)

function field_label(key::Symbol)
    labels = Dict(
        :algorithm => "Алгоритм",
        :seed => "Зерно",
        :populationSize => "Размер популяции",
        :generations => "Поколения",
        :crossoverRate => "Вероятность скрещивания",
        :mutationRate => "Вероятность мутации",
        :swarmSize => "Размер роя",
        :iterations => "Итерации",
        :inertia => "Инерция",
        :cognitive => "Когнитивный коэффициент",
        :social => "Социальный коэффициент",
        :chains => "Число цепочек",
        :initialTemp => "Начальная температура",
        :coolingRate => "Скорость охлаждения",
        :stepSigma => "Сигма шага"
    )

    return get(labels, key, String(key))
end

domain_clamp(value::Real) = clamp(Float64(value), DOMAIN_MIN, DOMAIN_MAX)

function domain_clamp(point::AbstractVector{<:Real})
    return [domain_clamp(point[1]), domain_clamp(point[2])]
end

random_point(rng::AbstractRNG) = [DOMAIN_MIN + rand(rng) * (DOMAIN_MAX - DOMAIN_MIN), DOMAIN_MIN + rand(rng) * (DOMAIN_MAX - DOMAIN_MIN)]

function field_value(source, key::Symbol, default=nothing)
    if source isa AbstractDict
        return get(source, String(key), default)
    end

    return hasproperty(source, key) ? getproperty(source, key) : default
end

field_present(source, key::Symbol) = field_value(source, key, nothing) !== nothing

function require_number(source, key::Symbol; default=nothing, min=nothing, max=nothing, integer::Bool=false, open_min::Bool=false, open_max::Bool=false)
    label = field_label(key)
    value = field_value(source, key, default)
    value === nothing && throw(ValidationError("Поле «$(label)» обязательно"))
    value isa Number || throw(ValidationError("Поле «$(label)» должно быть числом"))
    isfinite(value) || throw(ValidationError("Поле «$(label)» должно быть конечным числом"))

    if integer
        rounded = round(Int, value)
        rounded == value || throw(ValidationError("Поле «$(label)» должно быть целым числом"))
        numeric = rounded
    else
        numeric = Float64(value)
    end

    if min !== nothing
        open_min ? numeric > min || throw(ValidationError("Поле «$(label)» должно быть больше $(min)")) : numeric >= min || throw(ValidationError("Поле «$(label)» должно быть не меньше $(min)"))
    end

    if max !== nothing
        open_max ? numeric < max || throw(ValidationError("Поле «$(label)» должно быть меньше $(max)")) : numeric <= max || throw(ValidationError("Поле «$(label)» должно быть не больше $(max)"))
    end

    return numeric
end

function defaults_for_algorithm(algorithm::String)
    if algorithm == "ga"
        return Dict(
            "populationSize" => 80,
            "generations" => 120,
            "crossoverRate" => 0.85,
            "mutationRate" => 0.15,
            "elitism" => 2,
            "tournamentSize" => 3,
            "mutationSigma" => 25.0
        )
    elseif algorithm == "pso"
        return Dict(
            "swarmSize" => 50,
            "iterations" => 120,
            "inertia" => 0.72,
            "cognitive" => 1.49,
            "social" => 1.49,
            "maxVelocity" => 100.0
        )
    elseif algorithm == "sa"
        return Dict(
            "chains" => 8,
            "iterations" => 180,
            "initialTemp" => 250.0,
            "coolingRate" => 0.97,
            "stepSigma" => 40.0
        )
    end

    throw(ValidationError("Неподдерживаемый алгоритм: $(algorithm)"))
end

function resolve_params(algorithm::String, raw_params)
    defaults = defaults_for_algorithm(algorithm)
    params = raw_params === nothing ? Dict{String, Any}() : raw_params

    if algorithm == "ga"
        return Dict(
            "populationSize" => require_number(params, :populationSize; default=defaults["populationSize"], min=10, integer=true),
            "generations" => require_number(params, :generations; default=defaults["generations"], min=10, integer=true),
            "crossoverRate" => require_number(params, :crossoverRate; default=defaults["crossoverRate"], min=0.0, max=1.0),
            "mutationRate" => require_number(params, :mutationRate; default=defaults["mutationRate"], min=0.0, max=1.0),
            "elitism" => defaults["elitism"],
            "tournamentSize" => defaults["tournamentSize"],
            "mutationSigma" => defaults["mutationSigma"]
        )
    elseif algorithm == "pso"
        return Dict(
            "swarmSize" => require_number(params, :swarmSize; default=defaults["swarmSize"], min=10, integer=true),
            "iterations" => require_number(params, :iterations; default=defaults["iterations"], min=10, integer=true),
            "inertia" => require_number(params, :inertia; default=defaults["inertia"], min=0.0, max=1.5, open_min=true),
            "cognitive" => require_number(params, :cognitive; default=defaults["cognitive"], min=0.0, max=3.0, open_min=true),
            "social" => require_number(params, :social; default=defaults["social"], min=0.0, max=3.0, open_min=true),
            "maxVelocity" => defaults["maxVelocity"]
        )
    elseif algorithm == "sa"
        return Dict(
            "chains" => require_number(params, :chains; default=defaults["chains"], min=1, integer=true),
            "iterations" => require_number(params, :iterations; default=defaults["iterations"], min=10, integer=true),
            "initialTemp" => require_number(params, :initialTemp; default=defaults["initialTemp"], min=0.0, open_min=true),
            "coolingRate" => require_number(params, :coolingRate; default=defaults["coolingRate"], min=0.0, max=1.0, open_min=true, open_max=true),
            "stepSigma" => require_number(params, :stepSigma; default=defaults["stepSigma"], min=0.0, open_min=true)
        )
    end

    throw(ValidationError("Неподдерживаемый алгоритм: $(algorithm)"))
end

function tournament_pick(rng::AbstractRNG, population::Vector{Vector{Float64}}, fitness::Vector{Float64}, tournament_size::Int)
    winner = rand(rng, 1:length(population))
    winner_score = fitness[winner]

    for _ in 2:tournament_size
        contender = rand(rng, 1:length(population))
        contender_score = fitness[contender]
        if contender_score > winner_score
            winner = contender
            winner_score = contender_score
        end
    end

    return copy(population[winner])
end

function mutate_point(rng::AbstractRNG, point::Vector{Float64}, sigma::Float64)
    candidate = [point[1] + randn(rng) * sigma, point[2] + randn(rng) * sigma]
    return domain_clamp(candidate)
end

function run_ga(rng::AbstractRNG, params)
    population_size = Int(params["populationSize"])
    generations = Int(params["generations"])
    crossover_rate = Float64(params["crossoverRate"])
    mutation_rate = Float64(params["mutationRate"])
    elitism = Int(params["elitism"])
    tournament_size = Int(params["tournamentSize"])
    mutation_sigma = Float64(params["mutationSigma"])

    population = [random_point(rng) for _ in 1:population_size]
    fitness = [schwefel(individual) for individual in population]

    best_index = argmax(fitness)
    best_point = copy(population[best_index])
    best_value = fitness[best_index]
    history = Float64[]

    for _ in 1:generations
        ranked = sortperm(fitness; rev=true)
        new_population = [copy(population[index]) for index in ranked[1:elitism]]

        while length(new_population) < population_size
            parent_a = tournament_pick(rng, population, fitness, tournament_size)
            parent_b = tournament_pick(rng, population, fitness, tournament_size)

            child_a = copy(parent_a)
            child_b = copy(parent_b)

            if rand(rng) < crossover_rate
                alpha = rand(rng)
                child_a = domain_clamp([alpha * parent_a[1] + (1 - alpha) * parent_b[1], alpha * parent_a[2] + (1 - alpha) * parent_b[2]])
                child_b = domain_clamp([(1 - alpha) * parent_a[1] + alpha * parent_b[1], (1 - alpha) * parent_a[2] + alpha * parent_b[2]])
            end

            if rand(rng) < mutation_rate
                child_a = mutate_point(rng, child_a, mutation_sigma)
            end

            if rand(rng) < mutation_rate
                child_b = mutate_point(rng, child_b, mutation_sigma)
            end

            push!(new_population, child_a)
            if length(new_population) < population_size
                push!(new_population, child_b)
            end
        end

        population = new_population
        fitness = [schwefel(individual) for individual in population]
        generation_best_index = argmax(fitness)
        generation_best_value = fitness[generation_best_index]

        if generation_best_value > best_value
            best_value = generation_best_value
            best_point = copy(population[generation_best_index])
        end

        push!(history, best_value)
    end

    return Dict(
        "bestPoint" => best_point,
        "bestValue" => best_value,
        "history" => history,
        "iterations" => generations
    )
end

function run_pso(rng::AbstractRNG, params)
    swarm_size = Int(params["swarmSize"])
    iterations = Int(params["iterations"])
    inertia = Float64(params["inertia"])
    cognitive = Float64(params["cognitive"])
    social = Float64(params["social"])
    max_velocity = Float64(params["maxVelocity"])

    positions = [random_point(rng) for _ in 1:swarm_size]
    velocities = [[(rand(rng) * 2 - 1) * max_velocity, (rand(rng) * 2 - 1) * max_velocity] for _ in 1:swarm_size]
    personal_best_positions = [copy(position) for position in positions]
    personal_best_values = [schwefel(position) for position in positions]

    global_best_index = argmax(personal_best_values)
    global_best_position = copy(personal_best_positions[global_best_index])
    global_best_value = personal_best_values[global_best_index]
    history = Float64[]

    for _ in 1:iterations
        for particle in 1:swarm_size
            for dimension in 1:2
                r1 = rand(rng)
                r2 = rand(rng)
                velocities[particle][dimension] = clamp(
                    inertia * velocities[particle][dimension] +
                    cognitive * r1 * (personal_best_positions[particle][dimension] - positions[particle][dimension]) +
                    social * r2 * (global_best_position[dimension] - positions[particle][dimension]),
                    -max_velocity,
                    max_velocity
                )
                positions[particle][dimension] = domain_clamp(positions[particle][dimension] + velocities[particle][dimension])
            end

            candidate_value = schwefel(positions[particle])
            if candidate_value > personal_best_values[particle]
                personal_best_values[particle] = candidate_value
                personal_best_positions[particle] = copy(positions[particle])
            end

            if candidate_value > global_best_value
                global_best_value = candidate_value
                global_best_position = copy(positions[particle])
            end
        end

        push!(history, global_best_value)
    end

    return Dict(
        "bestPoint" => global_best_position,
        "bestValue" => global_best_value,
        "history" => history,
        "iterations" => iterations
    )
end

function run_sa(rng::AbstractRNG, params)
    chains = Int(params["chains"])
    iterations = Int(params["iterations"])
    initial_temp = Float64(params["initialTemp"])
    cooling_rate = Float64(params["coolingRate"])
    step_sigma = Float64(params["stepSigma"])

    current_points = [random_point(rng) for _ in 1:chains]
    current_values = [schwefel(point) for point in current_points]
    best_points = [copy(point) for point in current_points]
    best_values = copy(current_values)

    best_chain = argmax(best_values)
    global_best_point = copy(best_points[best_chain])
    global_best_value = best_values[best_chain]
    history = Float64[]

    for step in 1:iterations
        temperature = max(initial_temp * cooling_rate^(step - 1), 1.0e-9)

        for chain in 1:chains
            candidate_point = domain_clamp([current_points[chain][1] + randn(rng) * step_sigma, current_points[chain][2] + randn(rng) * step_sigma])
            candidate_value = schwefel(candidate_point)
            delta = candidate_value - current_values[chain]

            if delta >= 0 || rand(rng) < exp(delta / temperature)
                current_points[chain] = candidate_point
                current_values[chain] = candidate_value
            end

            if current_values[chain] > best_values[chain]
                best_values[chain] = current_values[chain]
                best_points[chain] = copy(current_points[chain])
            end

            if best_values[chain] > global_best_value
                global_best_value = best_values[chain]
                global_best_point = copy(best_points[chain])
            end
        end

        push!(history, global_best_value)
    end

    return Dict(
        "bestPoint" => global_best_point,
        "bestValue" => global_best_value,
        "history" => history,
        "iterations" => iterations
    )
end

function optimize_algorithm(algorithm::String, seed::Int, params)
    rng = MersenneTwister(seed)
    started = time_ns()

    result = if algorithm == "ga"
        run_ga(rng, params)
    elseif algorithm == "pso"
        run_pso(rng, params)
    elseif algorithm == "sa"
        run_sa(rng, params)
    else
        throw(ValidationError("Unsupported algorithm: $(algorithm)"))
    end

    elapsed_ms = Int(round((time_ns() - started) / 1_000_000))
    best_point = result["bestPoint"]

    return Dict(
        "algorithm" => algorithm,
        "functionId" => "schwefel",
        "objective" => "maximize",
        "bestPoint" => Dict("x" => best_point[1], "y" => best_point[2]),
        "bestValue" => result["bestValue"],
        "history" => result["history"],
        "iterations" => result["iterations"],
        "elapsedMs" => elapsed_ms,
        "paramsUsed" => params,
        "reference" => Dict("x" => REFERENCE_X, "y" => REFERENCE_Y, "value" => REFERENCE_VALUE)
    )
end

function meta_response()
    return Dict(
        "function" => Dict(
            "id" => "schwefel",
            "name" => "Функция Швефеля (корень синуса)",
            "objective" => "maximize",
            "bounds" => Dict("min" => DOMAIN_MIN, "max" => DOMAIN_MAX),
            "reference" => Dict("x" => REFERENCE_X, "y" => REFERENCE_Y, "value" => REFERENCE_VALUE)
        ),
        "algorithms" => [
            Dict("id" => "ga", "name" => "Генетический алгоритм", "description" => "Вещественный генетический алгоритм с турнирным отбором и арифметическим скрещиванием", "defaults" => defaults_for_algorithm("ga")),
            Dict("id" => "pso", "name" => "Метод роя частиц", "description" => "Непрерывный метод роя частиц с ограничением скоростей", "defaults" => defaults_for_algorithm("pso")),
            Dict("id" => "sa", "name" => "Параллельная имитация отжига", "description" => "Последовательная многозапусковая аппроксимация параллельной имитации отжига", "defaults" => defaults_for_algorithm("sa"))
        ]
    )
end

function json_response(payload, status::Int=200)
    return HTTP.Response(status, [
        "Content-Type" => "application/json",
        "Access-Control-Allow-Origin" => "*",
        "Access-Control-Allow-Headers" => "Content-Type",
        "Access-Control-Allow-Methods" => "GET, POST, OPTIONS"
    ], JSON3.write(payload))
end

function parse_payload(req::HTTP.Request)
    isempty(req.body) && throw(ValidationError("Тело запроса обязательно"))
    return JSON3.read(String(req.body))
end

function handle_optimize(req::HTTP.Request)
    payload = parse_payload(req)
    algorithm = String(field_value(payload, :algorithm, ""))
    isempty(algorithm) && throw(ValidationError("Поле «Алгоритм» обязательно"))

    algorithm in ("ga", "pso", "sa") || throw(ValidationError("Поле «Алгоритм» должно быть одним из: ga, pso, sa"))
    seed = require_number(payload, :seed; min=0, integer=true)
    params = resolve_params(algorithm, field_value(payload, :params, nothing))

    return json_response(optimize_algorithm(algorithm, seed, params))
end

function handle_request(req::HTTP.Request)
    if req.method == "OPTIONS"
        return json_response(Dict("status" => "ok"), 204)
    end

    path = HTTP.URI(req.target).path

    try
        if req.method == "GET" && path == "/api/health"
            return json_response(Dict("status" => "ok"))
        elseif req.method == "GET" && path == "/api/meta"
            return json_response(meta_response())
        elseif req.method == "POST" && path == "/api/optimize"
            return handle_optimize(req)
        end

        return json_response(Dict("error" => "Маршрут не найден"), 404)
    catch err
        if err isa ValidationError
            return json_response(Dict("error" => err.message), 400)
        end

        return json_response(Dict("error" => sprint(showerror, err)), 500)
    end
end

function start_server()
    host = get(ENV, "APP_HOST", "0.0.0.0")
    port = parse(Int, get(ENV, "APP_PORT", "8000"))
    @info "Starting Schwefel backend" host port timestamp=now()
    return HTTP.serve(handle_request, host, port; verbose=false)
end

end
