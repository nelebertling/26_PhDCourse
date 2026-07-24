using JuMP
using HiGHS

# You are given a set of orders. Each order has an origin, a destination, and a handling time. 
# You have a single vessel and have to plan the route the vessel should take to serve all orders. 
# You are given the travel time between each port. The objective is to minimize the total time to serve all orders. 
# Formulate this problem as an integer linear program.

# Number of ports
P = 5

# Number of orders (order 1 represents the start position of the vessel, order N represents the virtual destination after serving all orders)
C = 5 #number of orders
N = 5 + 2 #number of roder + start and termination 
o = C + 1 #virtual start node 
d = C + 2 #virtual termination node

# Origin of each order
origin = [1, 2, 3, 4, 5, 0, 0]

# Destination of each order
destination = [2, 3, 4, 5, 1, 0, 0]

# Handling time of each order
handling_time = [2, 3, 1, 4, 2, 0, 0]

# Time window start for each order 
time_window_start = [10, 0, 10, 5, 0, 0, 0]

# Time window end for each order 
time_window_end = [20, 20, 20, 30, 20, 100, 100]


# Travel time between each pair of ports
port_travel_time = [0 1 2 3 4;
                1 0 1 2 3;
                2 1 0 1 2;
                3 2 1 0 1;
                4 3 2 1 0]

# Travel time between the start position and each port.
start_travel_time = [2, 1, 2, 3, 4]

# TODO: Create a travel time matrix that indicates the time between the start of service of node i and the start of service of node j. 
# This include the service time and the travel time between each port. 
travel_time = zeros(N, N)
for i in 1:N, j in 1:N
    if i!=j
        if i==o && j<=C
            travel_time[i,j] = start_travel_time[origin[j]]
        elseif i<=C && j<=C
            travel_time[i,j] = port_travel_time[origin[i],destination[i]] +  handling_time[i] + port_travel_time[destination[i],origin[j]] #port travel time
        end
    end
end
display(travel_time)

# Create the model
model = Model(HiGHS.Optimizer)

# Define decision variables
@variable(model, x[1:N, 1:N], Bin) # x[i, j] = 1 if order i is served immediately before order j
@variable(model, y[1:N] >= 0) # t[i] is the time at which order i is served


# TODO: Define objective function
@objective(model, Min, sum(travel_time[i,j]*x[i,j] for i in 1:N, j in 1:N))

# TODO: Define constraints
#leave the virtual start node once
@constraint(model, leaveSN, sum(x[o,j] for j in 1:C)==1)
# never enter the virtual start node
@constraint(model, enterSN, sum(x[j,o] for j in 1:C)==0)

# never leave the virtual ende node 
@constraint(model, leaveEN, sum(x[d,j] for j in 1:C)==0)
# enter the virtual end node once
@constraint(model, enterEN, sum(x[j,d] for j in 1:C)==1)

# each port that is entered must be left as well
@constraint(model, flow[i in 1:C], sum(x[i,j] for j in 1:N) == sum(x[j,i] for j in 1:N))
@constraint(model, flowOne[i in 1:C], sum(x[i,j] for j in 1:N) == 1)

#the vessal must have finished service at node i and traveled to node j before the start of servicing node j
M = maximum(time_window_end)
@constraint(model, servicetime[i in 1:N, j in 1:N,i!=j], y[i] + travel_time[i,j] <= y[j] + M*(1 - x[i,j]))
# time windows correctness
@constraint(model, timewindows[i in 1:N], time_window_start[i]<=y[i]<=time_window_end[i])

# don't circle around one port
@constraint(model, circle[i in 1:N], x[i,i]==0)

# Solve the model
optimize!(model)

function find_next_order(current_order, x)
    for j in 1:N
        if j != current_order && value(x[current_order, j]) >= 0.5
            return j
        end
    end
    return nothing
end

# Check the solution status
if termination_status(model) == MOI.OPTIMAL

    # Reconstruct the route from the start node to the virtual destination.
    route = [o]
    time = [0]
    current_order = o
    while current_order != d
        global current_order = find_next_order(current_order, x)
        if isnothing(current_order)
            error("Could not reconstruct a complete route from the solution.")
        end
        push!(route, current_order)
        push!(time, value(y[current_order]))
    end

    println("Optimal route: ", route)
    println("Start time at each order: ", time)
    println("Total time to serve all orders: ", objective_value(model))
    

else
    println("No optimal solution found.")
end

