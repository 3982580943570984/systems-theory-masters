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
