module SchwefelBackend

using Dates
using HTTP
using JSON3
using Random

export handle_request, optimize_algorithm, resolve_params, schwefel, start_server

include("core.jl")
include("params.jl")
include("algorithms.jl")
include("api.jl")

end
