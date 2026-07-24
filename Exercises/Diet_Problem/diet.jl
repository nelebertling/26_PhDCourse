function readFoodData(filename)
    foodName = []
    foodServingUnit =[]
    c = []
    Fmin =[]
    Fmax = []
    F = 0
    file = open(filename)
    #read header
    readline(file)
    #read until end of file (eof)
    while !eof(file)
        data = split(readline(file),";") # split line in array
        push!(foodName,data[1]) # Food
        push!(foodServingUnit,data[2]) # serving
        push!(c, parse(Float32,data[3])) # price
        push!(Fmin,parse(Float32,data[4]))# min servings
        push!(Fmax,parse(Float32,data[5]))# max servings
        F+=1 #number of foods
    end
    close(file)
    return foodName, foodServingUnit, c, Fmin, Fmax, F
end

function readRequirementsData(filename)
    nutrientName = []
    nutrientUnit =[]
    Nmin =[]
    Nmax = []
    N = 0
    file = open(filename)
    #read header
    readline(file)
    #read until end of file (eof)
    while !eof(file)
        data = split(readline(file)) # split line in array
        push!(nutrientName,data[1]) # Nutrient
        push!(nutrientUnit,data[2]) # Unit
        push!(Nmin,parse(Float32,data[3]))# min level
        push!(Nmax,parse(Float32,data[4]))# max level
        N+=1 #number of nutrients
    end
    close(file)
    return nutrientName, nutrientUnit, Nmin, Nmax, N
end

function readNutrientData(F,N,filename)
    a = zeros(F,N)
    file = open(filename)
    #read header
    readline(file)
    #read data matrix.
    for i in 1:F
        data = split(readline(file),";")
        for j in 1:N
            a[i,j]=parse(Float32,data[j+1])#Note the first column is also an header
        end
    end
    close(file)
    return a
end

using JuMP
using HiGHS
using Printf
data_dir = @__DIR__
foodName, foodUnit, c, Fmin, Fmax, F = readFoodData(joinpath(data_dir,"diet_food.txt"))
nutrientName, nutrientUnit, Nmin, Nmax, N = readRequirementsData(joinpath(data_dir,"diet_requirements.txt"))
a = readNutrientData(F,N,joinpath(data_dir,"diet_nutrients.txt"))

m = Model(HiGHS.Optimizer)

@variable(m, x[1:F] >=0)

# TODO: Add the model implementation here
@objective(m, Min, sum(c[i]x[i] for i in 1:F))
@constraint(m,[j in 1:N],Nmin[j] <= sum( a[i,j]*x[i] for i in 1:F) <= Nmax[j])
@constraint(m,[i in 1:F],Fmin[i] <= x[i] <= Fmax[i])

optimize!(m)


totCal = 0
for i in 1:F
    if value(x[i])>0
        cal = a[i,1]*value(x[i])
        global totCal+=cal
        println("Eat $(@sprintf("%.2f",value(x[i]))) servings of $(foodName[i]). Calories = $(@sprintf("%.2f",cal))")
    end
end
println("\n Total calories: $totCal")