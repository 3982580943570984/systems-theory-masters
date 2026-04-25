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
        :stepSigma => "Сигма шага",
        :earlyStopPatience => "Окно ранней остановки",
        :minImprovement => "Минимальное улучшение"
    )

    return get(labels, key, String(key))
end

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
            "mutationSigma" => 25.0,
            "earlyStopPatience" => 25,
            "minImprovement" => 1.0e-6
        )
    elseif algorithm == "pso"
        return Dict(
            "swarmSize" => 50,
            "iterations" => 120,
            "inertia" => 0.72,
            "cognitive" => 1.49,
            "social" => 1.49,
            "maxVelocity" => 100.0,
            "earlyStopPatience" => 25,
            "minImprovement" => 1.0e-6
        )
    elseif algorithm == "sa"
        return Dict(
            "chains" => 8,
            "iterations" => 180,
            "initialTemp" => 250.0,
            "coolingRate" => 0.97,
            "stepSigma" => 40.0,
            "earlyStopPatience" => 40,
            "minImprovement" => 1.0e-6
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
            "mutationSigma" => defaults["mutationSigma"],
            "earlyStopPatience" => require_number(params, :earlyStopPatience; default=defaults["earlyStopPatience"], min=1, integer=true),
            "minImprovement" => require_number(params, :minImprovement; default=defaults["minImprovement"], min=0.0)
        )
    elseif algorithm == "pso"
        return Dict(
            "swarmSize" => require_number(params, :swarmSize; default=defaults["swarmSize"], min=10, integer=true),
            "iterations" => require_number(params, :iterations; default=defaults["iterations"], min=10, integer=true),
            "inertia" => require_number(params, :inertia; default=defaults["inertia"], min=0.0, max=1.5, open_min=true),
            "cognitive" => require_number(params, :cognitive; default=defaults["cognitive"], min=0.0, max=3.0, open_min=true),
            "social" => require_number(params, :social; default=defaults["social"], min=0.0, max=3.0, open_min=true),
            "maxVelocity" => defaults["maxVelocity"],
            "earlyStopPatience" => require_number(params, :earlyStopPatience; default=defaults["earlyStopPatience"], min=1, integer=true),
            "minImprovement" => require_number(params, :minImprovement; default=defaults["minImprovement"], min=0.0)
        )
    elseif algorithm == "sa"
        return Dict(
            "chains" => require_number(params, :chains; default=defaults["chains"], min=1, integer=true),
            "iterations" => require_number(params, :iterations; default=defaults["iterations"], min=10, integer=true),
            "initialTemp" => require_number(params, :initialTemp; default=defaults["initialTemp"], min=0.0, open_min=true),
            "coolingRate" => require_number(params, :coolingRate; default=defaults["coolingRate"], min=0.0, max=1.0, open_min=true, open_max=true),
            "stepSigma" => require_number(params, :stepSigma; default=defaults["stepSigma"], min=0.0, open_min=true),
            "earlyStopPatience" => require_number(params, :earlyStopPatience; default=defaults["earlyStopPatience"], min=1, integer=true),
            "minImprovement" => require_number(params, :minImprovement; default=defaults["minImprovement"], min=0.0)
        )
    end

    throw(ValidationError("Неподдерживаемый алгоритм: $(algorithm)"))
end
