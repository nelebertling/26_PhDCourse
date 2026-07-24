# master_problem.jl

try
    using JuMP
    using HiGHS
catch
    error("JuMP.jl and HiGHS.jl are required. Install with: import Pkg; Pkg.add.(\"JuMP\", \"HiGHS\")")
end

"""
    solve_master_problem(data, active_columns; binary_y=false)

Solve the Restricted Master Problem (RMP) built on the current set of columns.

Notation follows the assingment description:
- x^{ks}_{ij}: commodity flow of k on arc (i,j) assigned to service/column s
- y_s: activation variable of service/column s

Implementation note:
- By default, the RMP is solved as an LP relaxation (0 <= y_s <= 1) to extract dual values.
- Set `binary_y=true` for a final integer heuristic solve on the generated columns.
"""
function solve_master_problem(data, active_columns; binary_y::Bool=false)
    # Cannot solve the problem if no initial columns are available.
    # You make it work if you add a slack variable with a large cost in the pricing problem.
    if isempty(active_columns)
        return nothing
    end

    # Index sets used in the model.
    N = data.N
    A = data.A
    K = data.K
    V = data.V
    S = collect(eachindex(active_columns))

    # Service cost c_s from each active column.
    c_s = Dict{Int,Float64}(s => Float64(active_columns[s].operating_cost) for s in S)

    # Arc capacity contribution u^s_ij induced by each active column.
    # For our current column structure:
    # - u^s_ij = capacity_teu if arc (i,j) belongs to the service s
    # - u^s_ij = 0 otherwise
    u = Dict{Tuple{Int,Tuple{String,String}},Float64}()
    for s in S
        col = active_columns[s]
        arcs_in_col = Set(col.arcs)
        cap = Float64(col.capacity_teu)
        for a in A
            u[(s, a)] = (a in arcs_in_col) ? cap : 0.0
        end
    end

    # Vessel usage parameter m_v^s.
    # We assume each service uses one vessel of its declared class.
    m_vs = Dict{Tuple{String,Int},Float64}()
    for v in V, s in S
        m_vs[(v, s)] = active_columns[s].vessel_class == v ? 1.0 : 0.0
    end

    # Commodity transport cost c^k_ij.
    # The current teaching data does not provide commodity-specific values,
    # so we use c^k_ij = 0 for all k and (i,j).
    c_kij = Dict{Tuple{String,Tuple{String,String}},Float64}((k, a) => 0.0 for k in K for a in A)

    model = Model(HiGHS.Optimizer)

    # For better readability of the column generation logs, we keep the master problem solve silent.
    # We reactivete the output for the final integer solve so we can see what is going on with the MIP solver.
    if !binary_y
        set_silent(model)
    end

    # Decision variables:
    # x^{ks}_{ij} >= 0 and y_s either relaxed or binary.
    @variable(model, x[k in K, a in A, s in S] >= 0)
    if binary_y
        @variable(model, y[s in S], Bin)
    else
        @variable(model, 0 <= y[s in S] <= 1)
    end

    # Objective:
    # min sum_{s in S} c_s y_s + sum_{k in K} sum_{(i,j) in A} c^k_ij sum_{s in S} x^{ks}_{ij}
    @objective(
        model,
        Min,
        sum(c_s[s] * y[s] for s in S) +
        sum(c_kij[(k, a)] * x[k, a, s] for k in K, a in A, s in S)
    )

    # Flow balance constraints:
    # sum_s sum_{(i,j) in Delta_i^+} x^{ks}_{ij} - sum_s sum_{(i,j) in Delta_i^-} x^{ks}_{ij} = xi_i^k
    @constraint(
        model,
        flow_balance[i in N, k in K],
        sum(x[k, a, s] for s in S for a in data.Delta_plus[i]) -
        sum(x[k, a, s] for s in S for a in data.Delta_minus[i]) == data.xi[(i, k)]
    )

    # Capacity linking constraints in pricing notation (dual: pi^v_{ij}):
    # sum_{k} sum_{s in S_v} x^{ks}_{ij} <= sum_{s in S_v} u^s_ij y_s
    @constraint(
        model,
        capacity_link[v in V, a in A],
        sum(x[k, a, s] for k in K, s in S if active_columns[s].vessel_class == v) <=
        sum(u[(s, a)] * y[s] for s in S if active_columns[s].vessel_class == v)
    )

    # Fleet availability constraints (dual in description: sigma_v):
    # sum_s m_v^s y_s <= m_v
    @constraint(
        model,
        fleet_availability[v in V],
        sum(m_vs[(v, s)] * y[s] for s in S) <= data.fleet_availability[v]
    )

    optimize!(model)

    term_status = termination_status(model)
    prim_status = primal_status(model)

    if term_status != MOI.OPTIMAL
        return (
            status = term_status,
            primal_status = prim_status,
            objective_value = nothing,
            dual_capacity_class_arc = Dict{Tuple{String,Tuple{String,String}},Float64}(),
            dual_fleet = Dict{String,Float64}(),
            y = Dict{Int,Float64}(),
            x = Dict{Tuple{String,Tuple{String,String},Int},Float64}()
        )
    end

    # read the dual values for the capacity linking and fleet availability constraints to pass to the pricing problem.
    dual_capacity_class_arc = Dict{Tuple{String,Tuple{String,String}},Float64}()
    dual_fleet = Dict{String,Float64}()

    # Duals are only available/meaningful for the LP relaxation.
    if !binary_y
        # Sign is adjusted to match pi^v_{ij} >= 0 notation for <= rows.
        for v in V, a in A
            dual_capacity_class_arc[(v, a)] = -dual(capacity_link[v, a])
        end

        for v in V
            dual_fleet[v] = -dual(fleet_availability[v])
        end
    end

    # Collect the primal variable values for potential debugging/inspection of the master problem solution.
    y_val = Dict{Int,Float64}(s => value(y[s]) for s in S)

    x_val = Dict{Tuple{String,Tuple{String,String},Int},Float64}()
    for k in K, a in A, s in S
        xv = value(x[k, a, s])
        if xv > 1e-8
            x_val[(k, a, s)] = xv
        end
    end

    return (
        status = term_status,
        primal_status = prim_status,
        objective_value = objective_value(model),
        dual_capacity_class_arc = dual_capacity_class_arc,
        dual_fleet = dual_fleet,
        y = y_val,
        x = x_val
    )
end

"""
    solve_master_problem_integer(data, active_columns)

Solve the final master problem as a MIP over the generated columns
to obtain a heuristic integer solution.
"""
function solve_master_problem_integer(data, active_columns)
    return solve_master_problem(data, active_columns; binary_y=true)
end

"""
    verify_rmp_solution(data, master_result, active_columns)

Check feasibility of the RMP solution against all constraints.

Returns a NamedTuple with:
- is_feasible::Bool
- num_violations::Int
- messages::Vector{String}
"""
function verify_rmp_solution(data, master_result, active_columns)
    N = data.N
    A = data.A
    K = data.K
    V = data.V
    S = collect(eachindex(active_columns))
    
    violations = String[]
    tolerance = 1e-5
    integer_tolerance = 1e-6
    
    # Extract solution
    x_sol = master_result.x
    y_sol = master_result.y
    
    # ========== Check 1: Flow Balance Constraints ==========
    # For each commodity k and node i:
    # sum_s sum_{(i,j) in Delta_i^+} x^{ks}_{ij} - sum_s sum_{(i,j) in Delta_i^-} x^{ks}_{ij} = xi_i^k
    
    for k in K, i in N
        outflow = sum((get(x_sol, (k, a, s), 0.0) for s in S for a in data.Delta_plus[i]); init=0.0)
        inflow = sum((get(x_sol, (k, a, s), 0.0) for s in S for a in data.Delta_minus[i]); init=0.0)
        flow_balance = outflow - inflow
        required = data.xi[(i, k)]
        violation = abs(flow_balance - required)
        
        if violation > tolerance
            push!(violations, "Flow balance violated at node $(i), commodity $(k): lhs=$(round(flow_balance; digits=4)) vs rhs=$(round(required; digits=4))")
        end
    end
    
    # ========== Check 2: Capacity Constraints ==========
    # For each vessel class v and arc (i,j):
    # sum_k sum_{s in S_v} x^{ks}_{ij} <= sum_{s in S_v} u^s_{ij} y_s
    
    for v in V, a in A
        # Left-hand side
        lhs = sum((get(x_sol, (k, a, s), 0.0) for k in K, s in S if active_columns[s].vessel_class == v); init=0.0)
        
        # Right-hand side
        rhs = sum((if a in active_columns[s].arcs && active_columns[s].vessel_class == v
                      active_columns[s].capacity_teu * get(y_sol, s, 0.0)
                  else
                      0.0
                  end for s in S); init=0.0)
        
        violation = lhs - rhs
        
        if violation > tolerance
            push!(violations, "Capacity constraint violated at class $(v), arc $(a[1])-$(a[2]): lhs=$(round(lhs; digits=4)) > rhs=$(round(rhs; digits=4))")
        end
    end
    
    # ========== Check 3: Fleet Constraints ==========
    # For each vessel class v:
    # sum_s m_v^s y_s <= m_v
    
    for v in V
        lhs = sum((get(y_sol, s, 0.0) for s in S if active_columns[s].vessel_class == v); init=0.0)
        rhs = data.fleet_availability[v]
        violation = lhs - rhs
        
        if violation > tolerance
            push!(violations, "Fleet constraint violated for class $(v): lhs=$(round(lhs; digits=4)) > rhs=$(round(rhs; digits=4))")
        end
    end

    # ========== Check 4: Integrality of service activation ==========
    # For integer final solves, y_s is expected to be binary.
    for s in S
        yv = get(y_sol, s, 0.0)
        if abs(yv - round(yv)) > integer_tolerance
            col = active_columns[s]
            push!(violations, "Integrality violated for service $(col.id): y=$(round(yv; digits=6))")
        end
    end
    
    # ========== Summary ==========
    is_feasible = isempty(violations)
    
    if is_feasible
        messages = ["✓ All constraints satisfied (flow balance, capacity, fleet, integrality)."]
    else
        messages = violations
    end
    
    return (
        is_feasible = is_feasible,
        num_violations = length(violations),
        messages = messages
    )
end