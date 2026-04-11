FROM julia:1.10

WORKDIR /app

COPY Project.toml ./
COPY src ./src
COPY test ./test
COPY server.jl ./

RUN julia --project=/app -e 'using Pkg; Pkg.add(["HTTP", "JSON3"]); Pkg.precompile()'

EXPOSE 8000

CMD ["julia", "--project=/app", "server.jl"]
