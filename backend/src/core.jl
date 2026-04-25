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

domain_clamp(value::Real) = clamp(Float64(value), DOMAIN_MIN, DOMAIN_MAX)

function domain_clamp(point::AbstractVector{<:Real})
    return [domain_clamp(point[1]), domain_clamp(point[2])]
end

random_point(rng::AbstractRNG) = [DOMAIN_MIN + rand(rng) * (DOMAIN_MAX - DOMAIN_MIN), DOMAIN_MIN + rand(rng) * (DOMAIN_MAX - DOMAIN_MIN)]
