using JuMP
using HiGHS

# Consider a network of 4 ports and 2 services. Each service has a fixed route. You are given a set of commodities that include
# a quantity to be shipped, an origin port and a destination port. The goal is to determine the flow of commodities on the network 
# that minimizes the total cost of transportation. The cost of transportation is given as a unit cost per arc. The flow on each arc 
# cannot exceed the capacity of the arc.


# Number of ports
P = 4

# Number of time periods
T = 4

# Cost of transportation per arc. We assume the cost does not change between services, so we only have a cost for each pair of ports.
cost = [1 2 3 4;
        2 3 4 5;
        3 4 5 6;
        4 5 6 7]

# ARCS
A = []
# Service 1 - ports 1 to 2 to 3 to 1 
# (from, to, service)
push!(A, (1, 2, 1))
push!(A, (2, 3, 1))
push!(A, (3, 1, 1))

# Service 2 - ports 1 to 3 to 4 to 1
push!(A, (1, 2, 2))
push!(A, (2, 4, 2))
push!(A, (4, 1, 2))
num_arcs = length(A)

# Capacity of each arc
capacity = Dict((1, 2, 1) => 20,
                (2, 3, 1) => 25,
                (3, 1, 1) => 30,
                (1, 2, 2) => 20,
                (2, 4, 2) => 25,
                (4, 1, 2) => 30)
# Number of commodities
K  = 4

# Commodity quantity
quantity = [5, 10, 15, 20]
# Origin and destination ports for each commodity
origin = [1, 1, 2, 3]
destination = [3, 4, 1, 1]

# Create a model
m = Model(HiGHS.Optimizer)

# TODO: Define decision variables
@variable(m, x[1:K,1:num_arcs]>= 0)

# TODO: Define objective function
@objective(m, Min, sum(x[k,a]*cost[A[a][1],A[a][2]] for k in 1:K, a in 1:num_arcs))

# TODO: Define constraints
# 1. Constraint:Transport flow balance constraint: positive source, negative sink
supply = [zeros(P) for k in 1:K]
for k in 1:K
    supply[k][origin[k]]      =  quantity[k]
    supply[k][destination[k]] = -quantity[k]
end


# if port 𝑖 is the origin port of commodity �
@constraint(m, flow[k in 1:K,i in 1:P], sum(x[k,a] for a in 1:num_arcs if A[a][1] == i) # out of p
                                      -sum(x[k,a] for a in 1:num_arcs if A[a][2] == i)== (origin[k]==i ? quantity[k] : destination[k]==i ? -quantity[k] : 0))

#The capacity of the vessel in the arc 
@constraint(m, [a in 1:num_arcs], sum( x[k,a] for k in 1:K)<= capacity[A[a]])


# Solve the model
optimize!(m)

# Check the status of the solution
status = termination_status(m)
if status == MOI.OPTIMAL
    # TODO: Retrieve and print the optimal flow of each commodity on the arcs
    println("Total cost: ", objective_value(model))
    println()
    println("Arc flows:")
    println("  (from, to, svc) | ", join(["K$k" for k in 1:K], "  "), "  | total")
    println("-" ^ 45)
    for a in 1:num_arcs
        from, to, svc = A[a]
        flows = [round(Int, value(x[k,a])) for k in 1:K]
        total = sum(flows)
        if total > 0  # only print arcs that are actually used
            println("  ($from → $to, s$svc)   | ", join(lpad.(flows, 3), "  "), "  |  $total")
        end
    end
else
    println("No optimal solution found. Status: ", status)
end
