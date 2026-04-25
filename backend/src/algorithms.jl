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

function update_stagnation(best_value::Float64, last_improvement_value::Float64, stagnant_steps::Int, min_improvement::Float64)
    if best_value - last_improvement_value > min_improvement
        return best_value, 0
    end

    return last_improvement_value, stagnant_steps + 1
end

function run_ga(rng::AbstractRNG, params)
    population_size = Int(params["populationSize"])
    generations = Int(params["generations"])
    crossover_rate = Float64(params["crossoverRate"])
    mutation_rate = Float64(params["mutationRate"])
    elitism = Int(params["elitism"])
    tournament_size = Int(params["tournamentSize"])
    mutation_sigma = Float64(params["mutationSigma"])
    early_stop_patience = Int(params["earlyStopPatience"])
    min_improvement = Float64(params["minImprovement"])

    population = [random_point(rng) for _ in 1:population_size]
    fitness = [schwefel(individual) for individual in population]

    best_index = argmax(fitness)
    best_point = copy(population[best_index])
    best_value = fitness[best_index]
    last_improvement_value = best_value
    stagnant_steps = 0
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
        last_improvement_value, stagnant_steps = update_stagnation(best_value, last_improvement_value, stagnant_steps, min_improvement)
        stagnant_steps >= early_stop_patience && break
    end

    return Dict(
        "bestPoint" => best_point,
        "bestValue" => best_value,
        "history" => history,
        "iterations" => length(history),
        "requestedIterations" => generations,
        "stoppedEarly" => length(history) < generations
    )
end

function run_pso(rng::AbstractRNG, params)
    swarm_size = Int(params["swarmSize"])
    iterations = Int(params["iterations"])
    inertia = Float64(params["inertia"])
    cognitive = Float64(params["cognitive"])
    social = Float64(params["social"])
    max_velocity = Float64(params["maxVelocity"])
    early_stop_patience = Int(params["earlyStopPatience"])
    min_improvement = Float64(params["minImprovement"])

    positions = [random_point(rng) for _ in 1:swarm_size]
    velocities = [[(rand(rng) * 2 - 1) * max_velocity, (rand(rng) * 2 - 1) * max_velocity] for _ in 1:swarm_size]
    personal_best_positions = [copy(position) for position in positions]
    personal_best_values = [schwefel(position) for position in positions]

    global_best_index = argmax(personal_best_values)
    global_best_position = copy(personal_best_positions[global_best_index])
    global_best_value = personal_best_values[global_best_index]
    last_improvement_value = global_best_value
    stagnant_steps = 0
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
        last_improvement_value, stagnant_steps = update_stagnation(global_best_value, last_improvement_value, stagnant_steps, min_improvement)
        stagnant_steps >= early_stop_patience && break
    end

    return Dict(
        "bestPoint" => global_best_position,
        "bestValue" => global_best_value,
        "history" => history,
        "iterations" => length(history),
        "requestedIterations" => iterations,
        "stoppedEarly" => length(history) < iterations
    )
end

function run_sa(rng::AbstractRNG, params)
    chains = Int(params["chains"])
    iterations = Int(params["iterations"])
    initial_temp = Float64(params["initialTemp"])
    cooling_rate = Float64(params["coolingRate"])
    step_sigma = Float64(params["stepSigma"])
    early_stop_patience = Int(params["earlyStopPatience"])
    min_improvement = Float64(params["minImprovement"])

    current_points = [random_point(rng) for _ in 1:chains]
    current_values = [schwefel(point) for point in current_points]
    best_points = [copy(point) for point in current_points]
    best_values = copy(current_values)

    best_chain = argmax(best_values)
    global_best_point = copy(best_points[best_chain])
    global_best_value = best_values[best_chain]
    last_improvement_value = global_best_value
    stagnant_steps = 0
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
        last_improvement_value, stagnant_steps = update_stagnation(global_best_value, last_improvement_value, stagnant_steps, min_improvement)
        stagnant_steps >= early_stop_patience && break
    end

    return Dict(
        "bestPoint" => global_best_point,
        "bestValue" => global_best_value,
        "history" => history,
        "iterations" => length(history),
        "requestedIterations" => iterations,
        "stoppedEarly" => length(history) < iterations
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
        "requestedIterations" => result["requestedIterations"],
        "stoppedEarly" => result["stoppedEarly"],
        "elapsedMs" => elapsed_ms,
        "paramsUsed" => params,
        "reference" => Dict("x" => REFERENCE_X, "y" => REFERENCE_Y, "value" => REFERENCE_VALUE)
    )
end
