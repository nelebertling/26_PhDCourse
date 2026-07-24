# solution.jl

try
    using JuMP
    using HiGHS
catch
    error("JuMP.jl and HiGHS.jl are required. Install with: import Pkg; Pkg.add.(\"JuMP\", \"HiGHS\")")
end

"""
    generate_initial_columns(data)

Build an initial set of columns for the restricted master problem.

Hint:
- A simple initialization is to create one 2-arc service per undirected pair.
"""
function generate_initial_columns(data)
    columns = NamedTuple[]
    service_id = 1
    println("Generating initial columns for the restricted master problem...")
    # print data structure to understand what is available for generating initial columns
    # print the data types and its field
    println("Data structure: ", typeof(data))
    for field in fieldnames(typeof(data))
        println(field)
    end

    # TODO: Implement a procedure to generate initial columns based on the instance data.
    # For example, you could create a simple 2-arc service for each undirected pair of ports (i,j) and each vessel class v. 
    # This would give you a starting pool of services that cover direct round trips between pairs of ports, which can be improved 
    # upon by the pricing problem.
    # Make sure to avoid duplicate columns for the same port pair and vessel class.
    pairs = [(i, j) for i in data.N for j in data.N if i < j]  # undirected pairs of ports

    println("Generating initial columns for undirected pairs of ports: ", pairs)
    for (terminal1, terminal2) in pairs
        println("Creating initial service between terminals ", terminal1, " and ", terminal2, "...")
        println("  Generating columns for vessel classes...")
        for vessel_class in data.V
            println("    Vessel class: ", vessel_class)
            # Create a simple 2-arc service between the two terminals (round trip)
            # NOTE: You need to make sure to follow the data structure of the column as expoected by the rest of the framework.
            # Following you find an example where a service between ports 1 and 2 is created for specific vessel class v.
            push!(columns, (
                # The id of the column is just a name. I use the prescript init for initial columns and pr for pricing columns, 
                # but you can choose any naming convention you like.
                id = "init_" * string(service_id),
                # The vessel class used for this service. You can choose any class from the instance data, but make sure to be 
                # consistent with the cost and capacity parameters you use for this column.
                arcs = [(terminal1, terminal2), (terminal2, terminal1)],
                vessel_class = vessel_class,
                # The capacity contribution of this service. For a simple 2-arc service, you can set this to the capacity of the vessel class you chose.
                capacity_teu = data.capacity_teu[vessel_class],
                # The operating cost of this service. You can compute this based on the arc costs and fixed service cost for the vessel class you chose. 
                # For example, if the cost of traveling from port 1 to port 2 with vessel class V2000 is c_12 and the cost of traveling back 
                # from port 2 to port 1 is c_21, and the fixed service cost for V2000 is f_V2000, then the total operating cost of this 2-arc 
                # service would be c_12 + c_21 + f_V2000. You can get the arc costs from the instance data using data.arc_cost_usd[(i, j, v)] 
                # and the fixed service cost using data.pricing_fixed_service_cost_usd[v].
                operating_cost = data.arc_cost_usd[(terminal1, terminal2, vessel_class)] + 
                                    data.arc_cost_usd[(terminal2, terminal1, vessel_class)] + 
                                    data.pricing_fixed_service_cost_usd[vessel_class]
            ))
            service_id += 1
        end
    end
    
    # push!(columns, (
        
    #     id = "init_" * string(service_id),
    #     # The arcs in the service. In this example, we create a simple 2-arc service that goes from port 1 to port 2 and back.
    #     arcs = [(1, 2), (2, 1)],
        
    #     vessel_class = "V2000",
    #     # The capacity contribution of this service. For a simple 2-arc service, you can set this to the capacity of the vessel class you chose.
    #     capacity_teu = data.capacity_teu["V2000"],
    #     # The operating cost of this service. You can compute this based on the arc costs and fixed service cost for the vessel class you chose. 
    #     # For example, if the cost of traveling from port 1 to port 2 with vessel class V2000 is c_12 and the cost of traveling back 
    #     # from port 2 to port 1 is c_21, and the fixed service cost for V2000 is f_V2000, then the total operating cost of this 2-arc 
    #     # service would be c_12 + c_21 + f_V2000. You can get the arc costs from the instance data using data.arc_cost_usd[(i, j, v)] 
    #     # and the fixed service cost using data.pricing_fixed_service_cost_usd[v].
    #     operating_cost = data.arc_cost_usd[(1, 2, "V2000")] + data.arc_cost_usd[(2, 1, "V2000")] + data.pricing_fixed_service_cost_usd["V2000"]
    # ))

    #remember to increment the service_id for each new column you create to ensure unique ids.
    # service_id += 1

    return columns
end

"""
    solve_pricing_problem(data, master_result, active_columns)

Student implementation of the Pricing Problem.

Parameter mapping to notation in latex/description.tex:
- data.N, data.A, data.V: sets N, A, V
- active_columns: current RMP service set \bar{S}
- master_result.dual_capacity_class_arc[(v,(i,j))]: capacity duals pi^v_ij
- master_result.dual_fleet: duals from fleet constraints sigma_v
- data.arc_cost_usd[(i,j,v)]: cost term g^v_ij
- data.capacity_teu[v]: capacity contribution u_v
- data.pricing_fixed_service_cost_usd[v]: fixed pricing cost f_v
- data.pricing_max_visited_ports[v]: service size limit l_v
- M is computed in code from network size as |N| + 1

Expected output contract for main.jl:
- return a NamedTuple with fields:
  - has_improving_column::Bool
  - column (new service column when improving)
"""
function solve_pricing_problem(data, master_result, active_columns)
    if master_result === nothing || master_result.objective_value === nothing
        return (has_improving_column = false, column = nothing)
    end

    N = data.N
    A = data.A
    V = data.V

    # Map master duals to pricing notation:
    sigma = Dict{String,Float64}(v => Float64(master_result.dual_fleet[v]) for v in V)
    pi_class_arc = master_result.dual_capacity_class_arc

    # Pricing parameters are read from the instance data.
    l_v = data.pricing_max_visited_ports
    f_v = data.pricing_fixed_service_cost_usd

    M =  length(N)+1 # TODO: What value should the BigM for the sub-tour elimination constraints take?
    # M is computed in code from network size as |N| + 1
    
    model = Model(HiGHS.Optimizer)
    # used to silece the model output 
    set_silent(model)

    @variable(model, z[a in A, v in V], Bin) # which arcs are used in the service for each vessel class
    @variable(model, h[v in V], Bin) # which vessel class is used
    @variable(model, w[i in N, v in V], Bin) # which nodes are visited for each vessel class
    @variable(model, depot[i in N, v in V], Bin) # which node is the depot for each vessel class
    @variable(model, 0 <= t[i in N, v in V] <= length(N)) # MTZ sequencing variable for each node and vessel class


    @objective(
        model,
        Min,
        sum(f_v[v] * h[v] for v in V) +
        sum(data.arc_cost_usd[(a[1], a[2], v)] * z[a, v] for a in A, v in V) -
        sum(pi_class_arc[(v, a)] * data.capacity_teu[v] * z[a, v] for a in A, v in V) -
        sum(sigma[v] * h[v] for v in V)
    )

    # TODO: you have been given the decision variables and the objective function, including the reduced cost calculation. 
    # Now you need to implement the constraints of the pricing problem. Make sure to follow the notation and logic carefully, 
    # and to test your implementation on small instances to verify correctness before running the full column generation framework.

    #Following are the contraints you will need to implement.
    # Select exactly one vessel class for the new service.
    @constraint(model, vessel_class ,sum(h[v] for v in V) == 1)

    # Select one virtual depot for the selected vessel class.
    @constraint(model, set_depot[v in V], sum(depot[i, v] for i in N) == h[v])

    # Depot must be among visited ports.
    @constraint(model, depot_among_ports[i in N, v in V], depot[i, v] <= w[i, v])

    # Arc usage is only allowed for the selected vessel class.
    @constraint(model, arc_usage[a in A, v in V], z[a, v] <= h[v])

    # Service flow conservation on every node for each vessel class.
    @constraint(model, flow_conservation[i in N, v in V], sum(z[(i, j), v] for j in N if (i, j) in A) == sum(z[(j, i), v] for j in N if (j, i) in A))

    # Outgoing degree equals visit indicator.
    @constraint(model, outgoing_degree[i in N, v in V], sum(z[(i, j), v] for j in N if (i, j) in A) <= w[i, v])

    # Maximum number of visited nodes/arcs per vessel class.
    @constraint(model, max_visited_nodes[v in V], sum(w[i, v] for i in N) <= l_v[v])

    # Enforce a non-trivial service pattern. A service must use at least 2 arcs to be considered a service. 
    @constraint(model, non_trivial_service[v in V], sum(z[a, v] for a in A) >= 2 * h[v])

    # Depot-aware MTZ subtour elimination for each vessel class.
    # The depot node acts as the cycle break in sequencing.
    # Those are implemented for your convinience.
    @constraint(model, [i in N, v in V], t[i, v] <= length(N) * w[i, v])
    @constraint(model, [i in N, v in V], t[i, v] <= length(N) * (1 - depot[i, v]))
    @constraint(
        model,
        [a in A, v in V; a[1] != a[2]],
        t[a[2], v] >= t[a[1], v] + 1 - M * (1 - z[a, v] + depot[a[2], v])
    )

    optimize!(model)

    # check is a column is found
    if termination_status(model) != MOI.OPTIMAL
        return (has_improving_column = false, column = nothing)
    end

    # check if the column has negative reduced cost
    reduced_cost = objective_value(model)
    if reduced_cost >= -1e-6
        return (has_improving_column = false, column = nothing)
    end

    # collect the new column information from the pricing solution
    # which vessel class was used?
    selected_v = nothing
    for v in V
        if value(h[v]) > 0.5
            selected_v = v
            break
        end
    end
    if selected_v === nothing
        return (has_improving_column = false, column = nothing)
    end

    # which arcs are part of the service?
    selected_arcs = Tuple{String,String}[]
    for a in A
        if value(z[a, selected_v]) > 0.5
            push!(selected_arcs, a)
        end
    end
    if isempty(selected_arcs)
        return (has_improving_column = false, column = nothing)
    end

    # Avoid duplicate columns already present in the active set.
    new_arc_set = Set(selected_arcs)
    for col in active_columns
        if col.vessel_class == selected_v && Set(col.arcs) == new_arc_set
            return (has_improving_column = false, column = nothing)
        end
    end

    # calculate the operating cost
    operating_cost =
        sum(data.arc_cost_usd[(a[1], a[2], selected_v)] for a in selected_arcs) +
        Float64(f_v[selected_v])
    
    # collect the new column information into a NamedTuple to return to the main framework. Notice that I used the prefix "pr_" for pricing columns, but you can choose any naming convention you like as long as the id is unique among the columns in the active set.
    new_column = (
        id = "pr_" * string(length(active_columns) + 1),
        arcs = selected_arcs,
        vessel_class = selected_v,
        capacity_teu = data.capacity_teu[selected_v],
        operating_cost = operating_cost
    )
    return (has_improving_column = true, column = new_column)
end

"""
    print_used_services(master_result, active_columns; tolerance=1e-6)

Print services with positive activation in the RMP solution.
"""
function print_used_services(master_result, active_columns; tolerance::Float64=1e-6)
    
    # TODO: Implement a procedure to print the services that are used in the final solution. 
    # You can identify used services by looking at the values of the activation variables (y_s) 
    # in the master problem solution. For each active service, print its id, vessel class, arcs, 
    # and operating cost. You can also compute and print the total cost of the used services.
    println("running print_used_services...")
    println("\n=== Used Services in Final Solution ===")
    total_cost = 0.0
    for (i, col) in enumerate(active_columns)
        # Assuming master_result has a field `y` that contains the activation values for each column
        if haskey(master_result.y, i) && master_result.y[i] > tolerance            
            println("Service ID: ", col.id)
            println("  Vessel Class: ", col.vessel_class)
            println("  Arcs: ", col.arcs)
            println("  Operating Cost: \$", round(col.operating_cost; digits=2))
            total_cost += col.operating_cost
        end
    end
    println("  Total Cost: \$", round(total_cost; digits=2))
end

