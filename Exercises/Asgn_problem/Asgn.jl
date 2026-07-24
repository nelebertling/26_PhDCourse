using JuMP
using HiGHS
function print_gantt(model, N, B, H, vessel_types, arrival_times)
    # Extract assignments
    assignments = Dict()
    for i in 1:N, t in 1:H, b in 1:B
        if value(x[i,t,b]) > 0.5
            assignments[i] = (b, t)
        end
    end

    # Header row: hour numbers
    print("Berth |")
    for h in 0:H-1
        print(lpad(h, 3))
    end
    println()
    println("-" ^ (7 + H * 3))

    for b in 1:B
        berth_type = b <= 2 ? "S" : "L"
        print("  $b $berth_type |")

        for h in 0:H-1
            slot = h + 1  # slot t = h+1 maps to clock hour h
            cell = "  "   # default: idle

            for (i, (bi, t)) in assignments
                if bi == b
                    start_h = t - 1
                    if h == start_h
                        cell = lpad(i, 2, '0')   # handling: vessel number
                    elseif h >= arrival_times[i] && h < start_h
                        cell = ".."               # arrived but waiting
                    end
                end
            end

            print(" $cell")
        end
        println()
    end

    println("-" ^ (7 + H * 3))
    println("Legend: ## = handling  .. = waiting     = idle")
    println()

    # Summary table
    println("Vessel | Type | Arrival | Berth | Start | Wait")
    println("-" ^ 50)
    for i in 1:N
        if haskey(assignments, i)
            b, t = assignments[i]
            wait = (t) - arrival_times[i]
            vtype = vessel_types[i] == 1 ? "S" : "L"
            println("  $(lpad(i,2))   |  $vtype   |   $(lpad(arrival_times[i],2))    " *
                    "|   $b   |  $(lpad(t,2))   |  $wait")
        end
    end
    println("-" ^ 50)
    println("Total waiting time: ", round(Int, objective_value(model)), " hours")
end
# A terminal has 5 available berths. Berth 1 and 2 can accomadate small vessels, while berth 3, 4 and 5 can
# accommodate large vessels. For each vessel, you are given a type and the handling time is assumed to be 1 hour. 
# Considering a planning horizon of 48 hours, the cost of assinging a vessel to a berth at a specific time is
# given by the waiting time of the vessel (time between arrival and start of handling). 
# The objective is to minimize the total cost of assigning vessels to berths and time slots. Formulate this #
# problem as an integer linear program.

# Number of berths
B = 5

# Time horizon in hours
H = 48

# Vessel types
T = [1, 2] # 1 for small, 2 for large

# Number of vessels
N = 20

#Number of decisions: ships x berths x timeslots
d = 20 * 5 * 48

# Type of each vessel (1 for small, 2 for large)
vessel_types = [1, 1, 2, 2, 1, 2, 1, 2, 1, 2, 1, 1, 2, 2, 1, 2, 1, 2, 1, 2]
# Berths 1-2 → small (type 1);  Berths 3-5 → large (type 2)
small_berths = [1, 2]
large_berths = [3, 4, 5]

# Arrival time of each vessel
arrival_times = [9,3,20,21,6,20,27,1,13,16,13,9,2,10,9,28,25,16,0,19]

# Create the model
model = Model(HiGHS.Optimizer)

# TODO: Define decision variables
@variable(model, x[1:N, 1:H, 1:B], Bin)

# TODO: Define objective function
@objective(model, Min, sum(x[i,t,b]*max(0,(t)-arrival_times[i]) for i in 1:N,t in 1:H, b in 1:B))

# TODO: Define constraints
# 1. Every vessel is assigned to exactly one (berth, time-slot) pair
@constraint(model, assign[i in 1:N], sum(x[i,t,b] for t in 1:H, b in 1:B)==1)
# 2. At most one vessel per berth per time slot
@constraint(model, capacity[b in 1:B, t in 1:H], sum(x[i,t,b] for i in 1:N)<=1)
# 3. A vessel cannot start before it arrives
#    slot t  →  clock hour t-1; vessel i arrives at arrival_times[i]
#    so x[i,t,b] = 0 whenever t-1 < arrival_times[i]
@constraint(model, no_early[i in 1:N, t in 1:H, b in 1:B;
                             (t) < arrival_times[i]],
    x[i,t,b] == 0
)
# 4. Berth compatibility: small vessels (type 1) → berths 1-2 only
@constraint(model, small_compat[i in 1:N, t in 1:H, b in large_berths;
                                 vessel_types[i] == 1],
    x[i,t,b] == 0
)

# 5. Berth compatibility: large vessels (type 2) → berths 3-5 only
@constraint(model, large_compat[i in 1:N, t in 1:H, b in small_berths;
                                 vessel_types[i] == 2],
    x[i,t,b] == 0
)




# Solve the model
optimize!(model)

# Check the solution status
if termination_status(model) == MOI.OPTIMAL
    # TODO: Extract and print the solution
    println("Optimal total waiting time: ", objective_value(model), " hours\n")
    println("Schedule:")
    println("  Vessel | Berth | Start slot | Start hour | Wait (hrs)")
    for i in 1:N
        for t in 1:H, b in 1:B
            if value(x[i,t,b]) > 0.5   # binary, so this means = 1
                wait = (t-1) - arrival_times[i]
                println("    $i       $b        $t           $(t-1)          $wait")
            end
        end
    end
    print_gantt(model, N, B, H, vessel_types, arrival_times)

else
    println("No optimal solution found.")
end
