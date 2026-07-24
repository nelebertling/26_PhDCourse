using JuMP, HiGHS, Printf
include("trampInstanceReader.jl")


function tramp_shipping_model(inst::TrampInstance)
    #----INITIALIZATION----
    m = Model(HiGHS.Optimizer)

    #----SETS--------------
    N = 1:inst.num_nodes
    NC = 1:inst.num_cargo_nodes
    V = 1:inst.num_vessels

    NV = [vcat(inst.feasibleCargoes[v],[inst.origin, inst.destination]) for v in V]

    A =vec([(i=ii,j=jj) for ii in N, jj in N if (ii!=jj) && (jj<=inst.num_cargo_nodes || jj==inst.destination) && (ii!=inst.destination)])

    cargoComp = zeros(Int64,inst.num_vessels,inst.num_cargo_nodes)
    for v in V
        for i in inst.feasibleCargoes[v]
            cargoComp[v,i]=1
        end
    end

    #----VARIABLES---------
    @variable(m,x[V,N,N],Bin)
    @variable(m,t[V,N]>=0,Int)


    #----MODEL-------------

    #OBJECTIVE
    @objective(m,Min,sum((inst.serviceCost[v,a.i,a.j])*x[v,a.i,a.j] for v in V, a in A))

    #SUBJECT TO

    #Each customer is visited by at most one vessel
    @constraint(m,oneVisit[i=NC],sum(x[v,a.i,a.j] for v in V, a in A if a.i==i)==1)

    #Each ship must leave its origin
    @constraint(m,leaveOrig[v=V],sum(x[v,a.i,a.j] for a in A if a.i==inst.num_cargo_nodes+v)==1)

    #flow constraints
    @constraint(m,flow[i=NC,v=V],sum(x[v,a.i,a.j] for a in A if a.i==i)-sum(x[v,a.i,a.j] for a in A if a.j==i)==0)

    #Each ship must enter the depot
    @constraint(m,enterDepot[v=V],sum(x[v,a.i,a.j] for a in A if a.j==inst.destination)==1)

    #Cargo compatibility
    @constraint(m,campatibility[i=NC,v=V],sum(x[v,a.i,a.j] for a in A if a.i==i)<=cargoComp[v,i])


end
