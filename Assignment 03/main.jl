# Load parser functions defined in parser.jl
include("parser.jl")
# Load master problem functions defined in master_problem.jl
include("master_problem.jl")

# Load the solution file, which is where your code should be added.
include("solution.jl")
include("visualize.jl")

"""
    run_column_generation(data; max_iters=20)

Simple column generation loop that calls the master and pricing solvers.
Logs objective values, column additions, and convergence progress.
Notice that to make the runtime faster, we heuristically solve the column
generation up to 20 iterations or until no improving columns are found.
You are welcome to play around with the max_iters parameter or add 
additional stopping criteria (e.g. time limit, objective gap, etc.).
"""
function run_column_generation(data; max_iters::Int=20)
    # Active service columns used by the restricted master problem.
    # Those are the initial columns generated from the instance data.
    active_columns = generate_initial_columns(data)
    init_cols = length(active_columns)
    lp_obj_final = nothing
    iters_run = 0

    println("\n=== Column Generation Framework ===")
    println("Initial columns generated: ", length(active_columns))

    for iter in 1:max_iters
        iters_run = iter
        println("─" ^ 60)
        println("Column Generation Iteration: ", iter)
        println("─" ^ 60)
        println("Current pool size: ", length(active_columns), " columns")

        # Solve RMP with the current set of columns
        println("  [1/2] Solving Restricted Master Problem (RMP)...")
        master_result = solve_master_problem(data, active_columns)
        if master_result === nothing
            println("        ✗ Master problem did not return a result. Stopping.")
            break
        end
        
        rmp_obj = master_result.objective_value
        lp_obj_final = rmp_obj
        println("        ✓ RMP solved. Objective value: \$", round(rmp_obj; digits=2))
        println("        Extracting dual variables for pricing...")

        # Solve pricing with dual information from the RMP
        println("  [2/2] Solving Pricing Problem...")
        pricing_result = solve_pricing_problem(data, master_result, active_columns)
        if pricing_result === nothing
            println("        ✗ Pricing problem did not return a result. Stopping.")
            break
        end

        # Check if an improving column was found
        if !pricing_result.has_improving_column
            println("        ✓ Pricing problem solved.")
            println("        No improving column found (reduced cost ≥ 0).")
            println("\n*** Column Generation Converged ***")
            println("Final number of columns: ", length(active_columns))
            break
        end

        # New column found—add it to the pool
        new_col = pricing_result.column
        push!(active_columns, new_col)
        
        println("        ✓ Pricing problem solved.")
        println("        ✓ Improving column found!")
        println("           Vessel class: ", new_col.vessel_class)
        println("           Number of arcs: ", length(new_col.arcs))
        println("           Operating cost: \$", round(new_col.operating_cost; digits=2))
        println("           Column added to pool → new size: ", length(active_columns))
    end

    println("─" ^ 60)
    return (columns=active_columns, init_cols=init_cols, iters_run=iters_run, lp_obj=lp_obj_final)
end

"""
    main(instance_path="med8_instance.json")

Read a JSON instance file and run column generation.
Verifies the final solution is feasible.
"""
function main(instance_path::AbstractString="med8_instance.json")
    # Read and parse the instance data
    data = load_instance(instance_path)

    # Print a compact instance summary
    summarize_instance(data)


    # Run column generation to get the final set of active columns for the master problem
    t_start = time()
    cg_result = run_column_generation(data)
    columns      = cg_result.columns
    init_cols    = cg_result.init_cols
    iters_run    = cg_result.iters_run
    lp_obj       = cg_result.lp_obj

    # Instead of doing branch and price, we will finalize with a heuristic integer master solve on the generated columns.
    println("\n=== Final Integer Master Solve (Heuristic) ===")
    final_master_result = solve_master_problem_integer(data, columns)

    if final_master_result !== nothing && final_master_result.objective_value !== nothing
        println("✓ Integer master solved. Objective value: \$", round(final_master_result.objective_value; digits=2))

        print_used_services(final_master_result, columns)

        println("\n=== Solution Verification ===")
        verification = verify_rmp_solution(data, final_master_result, columns)
        if verification.is_feasible
            println("✓ Solution is FEASIBLE")
            for msg in verification.messages
                println("  ", msg)
            end
            generate_solution_svg(final_master_result, columns, data)

        runtime_s = time() - t_start
        save_results((
            instance  = data.instance_name,
            init_cols = init_cols,
            final_cols = length(columns),
            cg_iters  = iters_run,
            lp_obj    = something(lp_obj, NaN),
            ip_obj    = final_master_result.objective_value,
            runtime_s = runtime_s,
        ))
        else
            println("✗ Solution has ", verification.num_violations, " constraint violation(s):")
            for msg in verification.messages
                println("  - ", msg)
            end
        end
    else
        println("✗ Could not solve final integer master problem")
    end

end

print("Start med5:")
main("med5_instance.json")

print("Start med8:")
main("med8_instance.json")
