struct BAPInstance
    Berths
    Ships
    berthOpen
    berthClose
    shipArrival
    shipDeparture
    handlingTime
    berthCapacity
    shipSize
end


function getSlideInstanceData()
    Berths = 2
    Ships = 2
    berthOpen = [1,1]
    berthClose = [3,3]
    shipArrival = [1,1]
    shipDeparture = [3,2]
    handlingTime = [[2,1] [2,1]]
    berthCapacity = 1
    shipSize = [1,1]
    return BAPInstance(Berths, Ships, berthOpen, berthClose, shipArrival, shipDeparture, handlingTime,berthCapacity,shipSize)
end

function getLargerInstanceData(alpha, beta)
    Berths = 5
    Ships = 25
    berthOpen = [12,12,12,12,12]
    berthClose = [300,300,300,300,300]
    shipArrival = [71,90,39,17,12,117,94,29,43,79,2,129,123,43, 5,48,98,23,20,73,88,17,37,61,92]
    handlingTime = [[20,20,40,40,40] [44,44,88,88,88] [22,22,44,44,44] [14,14,28,28,28] [12,12,24,24,24] [30,30,60,60,60] [28,28,56,56,56] [6,6,12,12,12] [26,26,52,52,52] [22,22,44,44,44] [20,20,40,40,40] [16,16,32,32,32] [26,26,52,52,52] [14,14,28,28,28] [18,18,36,36,36] [34,34,68,68,68] [28,28,56,56,56] [16,16,32,32,32] [12,12,24,24,24] [20,20,40,40,40] [18,18,36,36,36] [8,8,16,16,16] [-1,18,12,12,18] [-1,30,20,20,30] [-1,24,16,16,24]]
    handlingTime = handlingTime * alpha
    shipDeparture = shipArrival+ceil.(Int32,[maximum(handlingTime'[i,:]) for i in 1:Ships]*beta)
    berthCapacity = 3
    shipSize = [1,3,1,1,2,1,2,3,3,2,2,1,1,1,1,3,2,1,2,3,3,1,2,1,2]
    return BAPInstance(Berths, Ships, berthOpen, berthClose, shipArrival, shipDeparture, handlingTime,berthCapacity,shipSize)
end


function getToyInstanceData()
    Berths = 2
    berthOpen = [1,3] # Original times before 1 indexing [0,2]
    berthClose = [16,16] # Original times before 1 indexing [15,15]
   
    Ships = 5
    shipArrival = [1,3,3,6,7] # Original times before 1 indexing [0,2,2,5,6]
    shipDeparture = [6,13,10,13,14]# Original times before 1 indexing [5,12,9,12,13]

    handlingTime = [[3,2] [-1,6] [4,3] [5,3] [4,3]]
    berthCapacity = 1
    shipSize = [1,1,1,1,1]
    return BAPInstance(Berths, Ships, berthOpen, berthClose, shipArrival, shipDeparture, handlingTime,berthCapacity,shipSize)
end