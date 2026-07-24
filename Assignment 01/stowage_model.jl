using JuMP, Gurobi, Printf
include("report_utils.jl")

# ── Data reader ───────────────────────────────────────────────────────────────

function readStowageInstance(filename)
    open(filename) do file
        dat = split(readline(file))
        nBays   = parse(Int64,   dat[1])
        nTiers  = parse(Int64,   dat[2])
        nRows   = parse(Int64,   dat[3])
        nPorts  = parse(Int64,   dat[4])
        nCranes = parse(Int64,   dat[5])
        L_lcg   = parse(Float64, dat[6])
        L_tcg   = parse(Float64, dat[7])
        bayLcg  = parse.(Float64, split(readline(file)))
        rowTcg  = parse.(Float64, split(readline(file)))
        QCSplit = [Array{Int64,1}() for q in 1:nCranes]
        for q in 1:nCranes
            QCSplit[q] = parse.(Int64, split(readline(file)))
        end
        n    = parse(Int64, readline(file))
        d    = parse.(Int64, split(readline(file)))
        w    = parse.(Int64, split(readline(file)))
        reef = parse.(Int64, split(readline(file)))
        t    = zeros(Int64, nBays, n)
        for i in 1:nBays
            row = parse.(Int64, split(readline(file)))
            for j in 1:n
                t[i,j] = row[j]
            end
        end
        return nBays, nTiers, nRows, nPorts, nCranes,
               L_lcg, L_tcg, bayLcg, rowTcg, QCSplit,
               n, d, w, reef, t
    end
end

# ── Instance printer ──────────────────────────────────────────────────────────

function printInstance(nBays, nTiers, nRows, nPorts, nCranes,
                       L_lcg, L_tcg, bayLcg, rowTcg, QCSplit,
                       n, d, w, r, t)
    println("="^50)
    println("STOWAGE INSTANCE SUMMARY")
    println("="^50)
    println("\n--- Dimensions ---")
    println("  Bays:   $nBays  Tiers: $nTiers  Rows: $nRows")
    println("  Ports:  $nPorts  Cranes: $nCranes")
    println("\n--- Gravity Limits ---")
    println("  L_lcg: $L_lcg  L_tcg: $L_tcg")
    println("\n--- Crane Bay Splits ---")
    for q in 1:nCranes
        println("  Crane $q → bays: $(QCSplit[q])")
    end
    println("\n--- Containers (n = $n) ---")
    println("  c  | dest | weight | reefer")
    println("  ---+------+--------+-------")
    for c in 1:n
        @printf("  %-3d| %-4d | %-6d | %d\n", c, d[c], w[c], r[c])
    end
    println("="^50)
end

# ── Main model ────────────────────────────────────────────────────────────────
#
# Parameters
#   filename  : path to the instance file
#   case_name : label used for output files, e.g. "stowCaseA"
#   task      : 1 | 2 | 3  — controls which constraints/objective are built
#   report    : if true, compute metrics and write files to output/task<task>/

function main(filename::String, case_name::String; task::Int=1, report::Bool=true, variant::Int=1, alpha::Int=30)

    nBays, nTiers, nRows, nPorts, nCranes,
    L_lcg, L_tcg, bayLcg, rowTcg, QCSplit,
    n, d, w, reef, t = readStowageInstance(filename)

    # Sets
    B = 1:nBays
    T = 1:nTiers
    R = 1:nRows
    C = 1:n
    Q = 1:nCranes
    P = 1:nPorts

    # large M 
    M =  100

    printInstance(nBays, nTiers, nRows, nPorts, nCranes,
                  L_lcg, L_tcg, bayLcg, rowTcg, QCSplit,
                  n, d, w, reef, t)

    m = Model(Gurobi.Optimizer)
    set_time_limit_sec(m, 60.0)

    # ── Variables (all tasks) ─────────────────────────────────────────────────
    @variable(m, x[B, R, T, C], Bin)   # x[b,r,tier,c] = 1 if container c in cell (b,r,tier)
    @variable(m, y >= 0)                # makespan

    # Task 2: overstowage indicator per container (V1/V2) or per cell (V3)
    if task >= 2
        if variant in (1, 2)
            @variable(m, o[C], Bin)
        end
        if variant == 3
            @variable(m, 0 <= overstowage[B, R, T] <= 1)
        end
    end

    # Task 3: port-presence indicator per column × port
    if task >= 3
        @variable(m, port_stack[B,R,P], Bin)
        @variable(m, 0<=ports_per_stack[B,R]<=nTiers-1)
    end

    # ── Objective ─────────────────────────────────────────────────────────────
    if task == 1
        # Task 1: minimise crane makespan
        @objective(m, Min, y)

    elseif task == 2
        # Task 2: makespan + 30 s penalty per overstowing container
        if variant in (1, 2)
            @objective(m, Min, y + 30*sum(o))
        end
        if variant == 3
            @objective(m, Min, y + 30*sum(overstowage))
        end

    elseif task == 3
        # Task 3: makespan + alpha * number of distinct ports per column
        @objective(m, Min, y + 30*sum(overstowage) + alpha*sum(ports_per_stack))
    end

    # ── Constraints (all tasks) ───────────────────────────────────────────────

    # 1. transversal and longitudinal centers of gravity
    #    Two-sided |CG| <= L, checked on every voyage leg. p = 0 is the departure
    #    leg with ALL containers onboard (the fully-loaded ship); p = 1..nPorts-1
    #    are the legs after each discharge port. {c : d[c] > p} = cargo still aboard.
    @constraint(m, TCGub[p in 0:nPorts], sum(rowTcg[r]*w[c]*x[b,r,tier,c] for b in B, r in R, tier in T, c in C if d[c]>p)
        <=
        L_tcg*sum(w[c] for c in C if d[c]>p))
    @constraint(m, TCGlb[p in 0:nPorts], sum(rowTcg[r]*w[c]*x[b,r,tier,c] for b in B, r in R, tier in T, c in C if d[c]>p)
        >=
        -L_tcg*sum(w[c] for c in C if d[c]>p))

    @constraint(m, LCGub[p in 0:nPorts], sum(bayLcg[b]*w[c]*x[b,r,tier,c] for b in B, r in R, tier in T, c in C if d[c]>p)
        <=
        L_lcg*sum(w[c] for c in C if d[c]>p))
    @constraint(m, LCGlb[p in 0:nPorts], sum(bayLcg[b]*w[c]*x[b,r,tier,c] for b in B, r in R, tier in T, c in C if d[c]>p)
        >=
        -L_lcg*sum(w[c] for c in C if d[c]>p))

    # 2. all containers must be loaded
    @constraint(m, loadAllContainers[c in C], sum(x[b,r,tier,c] for b in B, r in R, tier in T) == 1)

    # 3. one container per cell
    @constraint(m, oneContainer[b in B, r in R, tier in T], sum(x[b,r,tier,c] for c in C) <= 1)

    # 4. heavier containers must be below lighter ones
    @constraint(m, heavierBelow[b in B, r in R, tier in 2:nTiers], sum(w[c]*x[b,r,tier-1,c] for c in C) >= sum(w[c]*x[b,r,tier,c] for c in C))

    # 5. container cannot be placed above an empty cell
    @constraint(m, notEmptyBelow[b in B, r in R, tier in 2:nTiers], sum(x[b,r,tier-1,c] for c in C) >= sum(x[b,r,tier,c] for c in C))

    # 6. containers with a later destination cannot be stacked below containers with an
    #    earlier destination (TODO: task 2 -> soft constraint)
    if task>=2 
        # only check neighbors
        if variant==1
            @constraint(m, penOverstowage[b in B, r in R, tier in 2:nTiers, c in C], 
                o[c] >= d[c] - sum(d[c2]*x[b,r,tier-1,c2] for c2 in C) - M*(1 - x[b,r,tier,c]))
        end
        if variant==2
        #check all combinations
            @constraint(m, penOverstowageAll[b in B, r in R, tier_u in 2:nTiers,tier_l in 1:nTiers-1, c in C;tier_l<tier_u], 
                o[c] >= d[c] - sum(d[c2]*x[b,r,tier_l,c2] for c2 in C) - M*(1 - x[b,r,tier_u,c]))
        end
        if variant == 3
            # overstowage: containers blocking other containers with later discharge ports
            @constraint(m, [b in B, r in R, t_u in 2:nTiers, t_l in 1:t_u-1, p in P], overstowage[b,r,t_u] >= sum(x[b,r,t_u,c] for c in C if d[c] > p) + sum(x[b,r,t_l,c] for c in C if d[c] <= p) - 1)
            # overstowage in bottom row is always 0
            @constraint(m, [b in B, r in R], overstowage[b,r,1] == 0)
            # limit overstowage by occupancy of the cell
            @constraint(m, [b in B, r in R, tier in 2:nTiers], overstowage[b,r,tier] <= sum(x[b,r,tier,c] for c in C))
        end
        if variant == 4
            @constraint(m, penOverstowageV4[b in B, r in R, tier_u in 2:nTiers, tier_l in 1:tier_u-1, c in C; d[c] > 1],
                o[c] >= x[b,r,tier_u,c] + sum(x[b,r,tier_l,c2] for c2 in C if d[c2] < d[c]) - 1)
        end
    end 
    # 7. reefers have to be placed in specific areas
    @constraint(m, reeferPlacement[c in C, b in B, r in R, tier in T; reef[c]==1 && (b ∉ 1:5 || r ∉ 2:3 || tier ∉ 1:2)],
        x[b,r,tier,c] == 0)

    # 8.
    @constraint(m, cranes[q in Q], y >= sum(t[b,c]*x[b,r,tier,c] for b in QCSplit[q], r in R, tier in T, c in C))
   
    # 9. Constraints to set port_stack and ports_per_stack for task 3
    if task == 3
        # for each row, bay, port ps[b,r,p] should be larger then the sum of the containers that are in that stack that have 
        @constraint(m,setPS[b in B,r in R, p in P], port_stack[b,r,p] >= sum(x[b,r,tier,c]  for tier in T, c in C  if d[c]==p))

        #for each row,bay pps[b,r] should have the sum of the ports inside the stack
        @constraint(m, setPPS[b in B, r in R], ports_per_stack[b,r]==sum(port_stack[b,r,p] for p in P)-1)
        
    end

    # ── Solve ─────────────────────────────────────────────────────────────────
    optimize!(m)
    status = termination_status(m)

    if !has_values(m)
        println("Task $task | $case_name | Infeasible or no solution found (status: $status)")
        return
    end

    println("Task $task | $case_name | Status: $status | Obj: $(objective_value(m))")

    # ── Reporting ─────────────────────────────────────────────────────────────
    if report
        lcg = sum(bayLcg[b] * w[c] * value(x[b,r,tier,c])
                  for b in B, r in R, tier in T, c in C) / sum(w)
        tcg = sum(rowTcg[r] * w[c] * value(x[b,r,tier,c])
                  for b in B, r in R, tier in T, c in C) / sum(w)
        qc1_moves = Int(round(sum(value(x[b,r,tier,c])
                               for b in QCSplit[1], r in R, tier in T, c in C)))
        qc2_moves = Int(round(sum(value(x[b,r,tier,c])
                               for b in QCSplit[2], r in R, tier in T, c in C)))
        loading_time = Float64(value(y))   # makespan only; excludes penalty for task 2/3

        extra = Dict{String,String}()
        if task >= 2
            n_ov, _ = compute_overstowage(value.(x), B, R, T, C, d)
            extra["n_overstow"] = string(n_ov)
            extra["makespan"]   = @sprintf("%.0f", value(y))
            if variant != 3  # o[c] per container (V1: adjacent tiers, V2: all pairs)
                n_overstow_model       = Int(round(sum(value(o[c]) for c in C)))
                extra["n_overstow_model"] = string(n_overstow_model)
                extra["overstowage_time"] = @sprintf("%.0f", 30.0 * n_overstow_model)
            else             # overstowage[b,r,t] per cell (V3: cell-based)
                n_overstow_cells          = Int(round(sum(value(overstowage[b,r,tier]) for b in B, r in R, tier in T)))
                extra["n_overstow_cells"] = string(n_overstow_cells)
                extra["n_overstow_model"] = string(n_overstow_cells)
                extra["overstowage_time"] = @sprintf("%.0f", 30.0 * n_overstow_cells)
            end
        end
        if task >= 3
            extra["alpha"]             = string(alpha)
            extra["n_ports_per_stack"] = string(Int(round(
                sum(value(ports_per_stack[b,r]) for b in B, r in R))))
        end
        save_run_results(case_name, objective_value(m), solve_time(m),
                         relative_gap(m), lcg, tcg, loading_time,
                         qc1_moves, qc2_moves; task=task, extra=extra)
        write_stowage_figure(case_name, value.(x), B, R, T, C, w, d, reef;
            task=task, variant=variant, makespan=loading_time, alpha=alpha)

    end
end

# ── Run ───────────────────────────────────────────────────────────────────────

directy = @__DIR__

# ---- Task 1 -----------------------------------------------------------------
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA"; task=1, report=true)
main(joinpath(directy, "stowCaseB.txt"), "stowCaseB"; task=1, report=true)

write_math_model_typ(1)
generate_results_table(["stowCaseA", "stowCaseB"]; task=1)

# ---- Task 2 (uncomment when ready) -----------------------------------------
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_v1"; task=2, variant=1)
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_v2"; task=2, variant=2)
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_v3"; task=2, variant=3)
main(joinpath(directy, "stowCaseB.txt"), "stowCaseB_v1"; task=2, variant=1)
main(joinpath(directy, "stowCaseB.txt"), "stowCaseB_v2"; task=2, variant=2)
main(joinpath(directy, "stowCaseB.txt"), "stowCaseB_v3"; task=2, variant=3)
write_math_model_typ(2)
generate_comparison_table(
    ["stowCaseA_v1","stowCaseB_v1"],
    ["stowCaseA_v2","stowCaseB_v2"],
    ["stowCaseA_v3","stowCaseB_v3"],
    ["Case A","Case B"])

# ---- Task 3 (uncomment when ready, adjust alpha inside main first) ----------
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_alpha10"; task=3, alpha=10, variant=3)
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_alpha30"; task=3, alpha=30, variant=3)
main(joinpath(directy, "stowCaseA.txt"), "stowCaseA_alpha60"; task=3, alpha=60, variant=3)
write_math_model_typ(3)
generate_results_table(["stowCaseA_alpha10", "stowCaseA_alpha30", "stowCaseA_alpha60"]; task=3)
write_ports_comparison_table([
    (1, "stowCaseA",         "Task 1"),
    (2, "stowCaseA_v3",      "Task 2 V3"),
    (3, "stowCaseA_alpha10", "Task 3 α=10"),
    (3, "stowCaseA_alpha30", "Task 3 α=30"),
    (3, "stowCaseA_alpha60", "Task 3 α=60"),
]; output_task=3)