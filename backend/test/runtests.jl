using Test
using HTTP
using JSON3

include("../src/SchwefelBackend.jl")

using .SchwefelBackend

function parse_body(response::HTTP.Response)
    return JSON3.read(String(response.body))
end

@testset "Schwefel function" begin
    @test schwefel([420.9687, 420.9687]) ≈ 837.9658 atol=1e-3
end

@testset "Optimizers" begin
    for algorithm in ("ga", "pso", "sa")
        params = resolve_params(algorithm, nothing)
        result_a = optimize_algorithm(algorithm, 42, params)
        result_b = optimize_algorithm(algorithm, 42, params)

        @test SchwefelBackend.DOMAIN_MIN <= result_a["bestPoint"]["x"] <= SchwefelBackend.DOMAIN_MAX
        @test SchwefelBackend.DOMAIN_MIN <= result_a["bestPoint"]["y"] <= SchwefelBackend.DOMAIN_MAX
        @test issorted(result_a["history"])
        @test result_a["iterations"] == length(result_a["history"])
        @test result_a["iterations"] <= result_a["requestedIterations"]
        @test result_a["bestValue"] == result_b["bestValue"]
        @test result_a["bestPoint"]["x"] == result_b["bestPoint"]["x"]
        @test result_a["bestPoint"]["y"] == result_b["bestPoint"]["y"]
    end
end

@testset "Early stopping" begin
    early_stop_params = Dict(
        "ga" => Dict(
            "populationSize" => 10,
            "generations" => 10,
            "crossoverRate" => 0.85,
            "mutationRate" => 0.15,
            "earlyStopPatience" => 1,
            "minImprovement" => 1.0e9
        ),
        "pso" => Dict(
            "swarmSize" => 10,
            "iterations" => 10,
            "inertia" => 0.72,
            "cognitive" => 1.49,
            "social" => 1.49,
            "earlyStopPatience" => 1,
            "minImprovement" => 1.0e9
        ),
        "sa" => Dict(
            "chains" => 1,
            "iterations" => 10,
            "initialTemp" => 250.0,
            "coolingRate" => 0.97,
            "stepSigma" => 40.0,
            "earlyStopPatience" => 1,
            "minImprovement" => 1.0e9
        )
    )

    for algorithm in ("ga", "pso", "sa")
        params = resolve_params(algorithm, early_stop_params[algorithm])
        result = optimize_algorithm(algorithm, 42, params)

        @test result["iterations"] == 1
        @test length(result["history"]) == 1
        @test result["stoppedEarly"]
    end
end

@testset "API" begin
    health = handle_request(HTTP.Request("GET", "/api/health"))
    meta = handle_request(HTTP.Request("GET", "/api/meta"))

    @test health.status == 200
    @test parse_body(health).status == "ok"
    @test meta.status == 200
    @test length(parse_body(meta).algorithms) == 3

    payload = Dict(
        "algorithm" => "ga",
        "seed" => 42,
        "params" => Dict(
            "populationSize" => 80,
            "generations" => 120,
            "crossoverRate" => 0.85,
            "mutationRate" => 0.15
        )
    )

    optimize = handle_request(HTTP.Request("POST", "/api/optimize", ["Content-Type" => "application/json"], JSON3.write(payload)))
    optimize_body = parse_body(optimize)

    @test optimize.status == 200
    @test optimize_body.algorithm == "ga"
    @test optimize_body.iterations == length(optimize_body.history)
    @test optimize_body.requestedIterations == 120
    @test optimize_body.iterations <= optimize_body.requestedIterations
    @test optimize_body.bestValue >= 670

    invalid_payload = Dict(
        "algorithm" => "ga",
        "seed" => 42,
        "params" => Dict("populationSize" => 5)
    )
    invalid = handle_request(HTTP.Request("POST", "/api/optimize", ["Content-Type" => "application/json"], JSON3.write(invalid_payload)))

    @test invalid.status == 400
end
