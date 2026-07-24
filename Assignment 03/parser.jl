# Parser for the teaching instance used in heuristic column generation assignments.

try
    using JSON3
catch
    error("JSON3.jl is required. Install with: import Pkg; Pkg.add(\"JSON3\")")
end

obj_haskey(obj, key::AbstractString) = haskey(obj, Symbol(key))
obj_get(obj, key::AbstractString) = obj[Symbol(key)]

function _to_string(x)
    return x isa String ? x : String(x)
end

function _build_directed_arcs_from_undirected(raw, vessel_ids, fixed_cost, variable_cost)
    directed = NamedTuple[]
    for e in raw.undirected_distances_nm
        i = _to_string(e.i)
        j = _to_string(e.j)
        d = Float64(e.distance_nm)

        for (a, b) in ((i, j), (j, i))
            cost_by_class = Dict{String,Float64}()
            for v in vessel_ids
                cost_by_class[v] = fixed_cost[v] + variable_cost[v] * d
            end
            push!(directed, (i = a, j = b, distance_nm = d, cost_usd_by_class = cost_by_class))
        end
    end
    return directed
end

function load_instance(path::AbstractString)
    raw = JSON3.read(read(path, String))

    N = [_to_string(t.id) for t in raw.terminals]
    V = [_to_string(v.id) for v in raw.vessel_classes]

    capacity_teu = Dict{String,Int}()
    fixed_cost_usd_per_arc = Dict{String,Float64}()
    variable_cost_usd_per_nm = Dict{String,Float64}()

    for v in raw.vessel_classes
        vid = _to_string(v.id)
        capacity_teu[vid] = Int(v.capacity_teu)
        fixed_cost_usd_per_arc[vid] = Float64(v.fixed_cost_usd_per_arc)
        variable_cost_usd_per_nm[vid] = Float64(v.variable_cost_usd_per_nm)
    end

    fleet_availability = Dict{String,Int}()
    for vid in V
        fleet_availability[vid] = Int(obj_get(raw.fleet_availability, vid))
    end

    if !obj_haskey(raw, "pricing_parameters")
        error("Missing pricing_parameters in instance JSON")
    end
    pricing = raw.pricing_parameters

    pricing_fixed_service_cost_usd = Dict{String,Float64}()
    for vid in V
        pricing_fixed_service_cost_usd[vid] = Float64(obj_get(pricing.fixed_service_cost_usd_by_class, vid))
    end

    pricing_max_visited_ports = Dict{String,Int}()
    for vid in V
        pricing_max_visited_ports[vid] = Int(obj_get(pricing.max_visited_ports_by_class, vid))
    end

    directed_arcs_data = if obj_haskey(raw, "directed_arcs")
        raw.directed_arcs
    else
        _build_directed_arcs_from_undirected(raw, V, fixed_cost_usd_per_arc, variable_cost_usd_per_nm)
    end

    A = Tuple{String,String}[]
    distance_nm = Dict{Tuple{String,String},Float64}()
    arc_cost_usd = Dict{Tuple{String,String,String},Float64}()

    for arc in directed_arcs_data
        i = _to_string(arc.i)
        j = _to_string(arc.j)
        d = Float64(arc.distance_nm)
        a = (i, j)

        push!(A, a)
        distance_nm[a] = d

        if obj_haskey(arc, "cost_usd_by_class")
            for vid in V
                arc_cost_usd[(i, j, vid)] = Float64(obj_get(arc.cost_usd_by_class, vid))
            end
        else
            for vid in V
                arc_cost_usd[(i, j, vid)] = fixed_cost_usd_per_arc[vid] + variable_cost_usd_per_nm[vid] * d
            end
        end
    end

    Delta_plus = Dict{String,Vector{Tuple{String,String}}}(i => Tuple{String,String}[] for i in N)
    Delta_minus = Dict{String,Vector{Tuple{String,String}}}(i => Tuple{String,String}[] for i in N)

    for a in A
        i, j = a
        push!(Delta_plus[i], a)
        push!(Delta_minus[j], a)
    end

    K = String[]
    origin = Dict{String,String}()
    destination = Dict{String,String}()
    q = Dict{String,Float64}()

    for c in raw.commodities
        kid = _to_string(c.id)
        push!(K, kid)
        origin[kid] = _to_string(c.origin)
        destination[kid] = _to_string(c.destination)
        q[kid] = Float64(c.demand_teu)
    end

    xi = Dict{Tuple{String,String},Float64}()
    for i in N
        for k in K
            xi[(i, k)] = 0.0
        end
    end
    for k in K
        xi[(origin[k], k)] = q[k]
        xi[(destination[k], k)] = -q[k]
    end

    return (
        instance_name = _to_string(raw.instance_name),
        N = N,
        A = A,
        K = K,
        V = V,
        Delta_plus = Delta_plus,
        Delta_minus = Delta_minus,
        capacity_teu = capacity_teu,
        fixed_cost_usd_per_arc = fixed_cost_usd_per_arc,
        variable_cost_usd_per_nm = variable_cost_usd_per_nm,
        fleet_availability = fleet_availability,
        pricing_fixed_service_cost_usd = pricing_fixed_service_cost_usd,
        pricing_max_visited_ports = pricing_max_visited_ports,
        distance_nm = distance_nm,
        arc_cost_usd = arc_cost_usd,
        origin = origin,
        destination = destination,
        q = q,
        xi = xi
    )
end

function summarize_instance(data)
    println("Instance: ", data.instance_name)
    println("Ports |N|: ", length(data.N))
    println("Arcs |A|: ", length(data.A))
    println("Commodities |K|: ", length(data.K))
    println("Vessel classes |V|: ", length(data.V))
    println("Total weekly demand (TEU): ", sum(values(data.q)))
end
