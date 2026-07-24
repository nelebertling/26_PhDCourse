
struct TrampInstance
    num_cargo_nodes::Int64
    num_vessels::Int64
    num_nodes::Int64
    origin::Array{Int64}
    destination::Int64
    arrivalTW::Array{Int64}
    departureTW::Array{Int64}
    travelTime::Array{Int64,3}
    serviceCost::Array{Int64,3}
    cargoCost::Array{Int64}
    feasibleCargoes::Array{Array{Int64}}
end

struct StochasticTrampInstance
    num_cargo_nodes::Int64
    num_vessels::Int64
    num_nodes::Int64
    origin::Array{Int64}
    destination::Int64
    arrivalTW::Array{Int64}
    departureTW::Array{Int64}
    travelTime::Array{Int64,3}
    serviceCost::Array{Int64,3}
    cargoCost::Array{Int64}
    feasibleCargoes::Array{Array{Int64}}
    rng_seed::Int64
    contractCargoes::Vector{Int64}
    spotCargoes::Vector{Int64}
    spotAvailabilityProbs::Vector{Float64}
    num_scenarios::Int64
    scenarios::Array{Int64,2}
end

function _read_deterministic_instance(file)
    ln = readline(file)
    dat = parse.(Int64,split(ln))
    # number of cargoes
    n = dat[1]
    # number of vessels
    m = dat[2]
    # start time windows
    ln = readline(file)
    startTW = parse.(Int64,split(ln))
    # end time windows
    ln = readline(file)
    endTW = parse.(Int64,split(ln))
    # travel times
    travel = zeros(Int64,m,n+m+1,n+m+1)
    for v in 1:m
        for i in 1:n+m+1
            ln = readline(file)
            dat = parse.(Int64,split(ln))
            for j in 1:n+m+1
                travel[v,i,j]=dat[j]
            end
        end
    end
    # service costs
    cost = zeros(Int64,m,n+m+1,n+m+1)
    for v in 1:m
        for i in 1:n+m+1
            ln = readline(file)
            dat = parse.(Int64,split(ln))
            for j in 1:n+m+1
                cost[v,i,j]=dat[j]
            end
        end
    end
    # cost of not shipping the cargo
    ln = readline(file)
    cargoCost = parse.(Int64,split(ln))
    # feasible cargo
    feasCargo = Array{Array{Int64}}(undef,m)
    for v in 1:m
        ln = readline(file)
        dat = parse.(Int64,split(ln))
        feasCargo[v]=dat
    end
    return TrampInstance(n,m,n+m+1,[n+v for v in 1:m],n+m+1,startTW,endTW,travel,cost,cargoCost,feasCargo)
end

function _parse_stochastic_metadata(file, n)
    while !eof(file)
        ln = strip(readline(file))
        if isempty(ln)
            continue
        end
        if ln == "STOCHASTIC_METADATA_BLOCK_START"
            eof(file) && error("Missing RNG seed in stochastic metadata block")
            rng_seed = parse(Int64, strip(readline(file)))

            eof(file) && error("Missing counts line in stochastic metadata block")
            counts = parse.(Int64, split(strip(readline(file))))
            length(counts) == 3 || error("Counts line must contain: num_contract num_spot num_scenarios")
            num_contract, num_spot, num_scenarios = counts
            num_contract + num_spot == n || error("num_contract + num_spot must equal num cargoes")

            eof(file) && error("Missing contract cargo line in stochastic metadata block")
            contractCargoes = parse.(Int64, split(strip(readline(file))))
            length(contractCargoes) == num_contract || error("Contract cargo count does not match num_contract")

            eof(file) && error("Missing spot cargo line in stochastic metadata block")
            spotCargoes = parse.(Int64, split(strip(readline(file))))
            length(spotCargoes) == num_spot || error("Spot cargo count does not match num_spot")

            eof(file) && error("Missing spot probability line in stochastic metadata block")
            spotAvailabilityProbs = parse.(Float64, split(strip(readline(file))))
            length(spotAvailabilityProbs) == num_spot || error("Spot probability count does not match num_spot")

            scenarios = zeros(Int64, n, num_scenarios)
            for s in 1:num_scenarios
                eof(file) && error("Missing scenario lines in stochastic metadata block")
                row = parse.(Int64, split(strip(readline(file))))
                length(row) == n || error("Scenario line must contain exactly n availability values")
                all(x -> x == 0 || x == 1, row) || error("Scenario values must be binary (0/1)")
                scenarios[:,s] = row
            end

            eof(file) && error("Missing STOCHASTIC_METADATA_BLOCK_END marker")
            end_marker = strip(readline(file))
            end_marker == "STOCHASTIC_METADATA_BLOCK_END" || error("Malformed stochastic metadata block end marker")

            contract_set = Set(contractCargoes)
            spot_set = Set(spotCargoes)
            isempty(intersect(contract_set, spot_set)) || error("Contract and spot cargo sets overlap")
            sort!(vcat(contractCargoes, spotCargoes)) == collect(1:n) || error("Contract and spot cargo sets must partition cargo IDs 1:n")

            for cargo in contractCargoes
                all(scenarios[cargo,s] == 1 for s in 1:num_scenarios) || error("Contract cargo $(cargo) must be available in all scenarios")
            end

            return (rng_seed=rng_seed,
                    contractCargoes=contractCargoes,
                    spotCargoes=spotCargoes,
                    spotAvailabilityProbs=spotAvailabilityProbs,
                    num_scenarios=num_scenarios,
                    scenarios=scenarios)
        end
    end
    error("No STOCHASTIC_METADATA_BLOCK_START marker found")
end

# This function reads the tramp shipping instance from a file.
# It only reads the deterministic part of the instance. If the file contains stochastic metadata, it will be ignored.
function readTrampInstance(filename)
    open(filename) do file
        try
            return _read_deterministic_instance(file)
        catch ex
            println(stderr, "There was a problem while reading the file.")
            throw(ex)
        end
    end
end

# This function reads the tramp shipping instance from a file, including the stochastic metadata if present.
function readStochasticInstance(filename)
    open(filename) do file
        try
            deterministic = _read_deterministic_instance(file)
            meta = _parse_stochastic_metadata(file, deterministic.num_cargo_nodes)
            return StochasticTrampInstance(
                deterministic.num_cargo_nodes,
                deterministic.num_vessels,
                deterministic.num_nodes,
                deterministic.origin,
                deterministic.destination,
                deterministic.arrivalTW,
                deterministic.departureTW,
                deterministic.travelTime,
                deterministic.serviceCost,
                deterministic.cargoCost,
                deterministic.feasibleCargoes,
                meta.rng_seed,
                meta.contractCargoes,
                meta.spotCargoes,
                meta.spotAvailabilityProbs,
                meta.num_scenarios,
                meta.scenarios
            )
        catch ex
            println(stderr, "There was a problem while reading the stochastic instance file.")
            throw(ex)
        end
    end
end
