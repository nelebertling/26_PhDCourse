// Template - University of Vienna | Universität Wien - Typst version
#import "lib.typ": template-univie, title-block, title-logo

#let author-name = "Nele Bertling"
#let author-email = "nele.bertling@univie.ac.at"

#let todo(content) = block(
  fill: rgb(255, 243, 205),
  stroke: rgb(255, 193, 7),
  inset: 8pt,
  radius: 4pt,
  width: 100%,
)[#text(fill: rgb(133, 100, 4))[*TODO:* #content]]

#let constraint(label, content) = block(
  inset: 8pt,
  radius: 4pt,
  width: 100%,
)[#text(weight: "bold")[#label:] #content]

#show: template-univie.with(author-name: author-name, author-email: author-email)

#title-logo

#title-block(
  [Network Design Assignment \ Column Generation for Maritime Liner Shipping],
  author: author-name,
  email: author-email,
)


= Introduction

Maritime network design determines which shipping services to operate and how to route
commodity flows through those services to satisfy origin–destination demand at minimum cost.
This assignment implements a _column generation_ approach to solve a service-based formulation
of the problem, avoiding the need to enumerate all possible services in advance.

The approach proceeds in two phases:
+ *Column generation (LP relaxation):* Iteratively solve a restricted master problem (RMP)
  and a pricing sub-problem to generate improving service columns, until no column with
  negative reduced cost can be found (or a iteration limit is reached).
+ *Integer heuristic:* Fix the generated column pool and solve the integer version of the
  master problem to obtain a feasible integer solution.

= Problem Formulation

The model selects a subset of services $S$ and routes commodities $K$ through those services
over a directed port network $(N, A)$, using vessel classes $V$. The full formulation minimises
total weekly operating and routing cost:

$
min quad sum_(s in S) c_s y_s + sum_(k in K) sum_((i,j) in A) sum_(s in S) c^k_(i j) x^(k s)_(i j)
$

subject to flow balance, capacity linking, and fleet availability constraints (see assignment
sheet for full notation). The binary variable $y_s in {0,1}$ activates service $s$; the
continuous variable $x^(k s)_(i j) >= 0$ routes commodity $k$ on arc $(i,j)$ via service $s$.

= Implementation

== Initial Columns

#todo[
  Describe your initialisation strategy here.
  How many initial columns did you generate?
  Why did you choose round-trip services?
]

To seed the restricted master problem we generate one direct round-trip service per undirected
port pair $(i, j)$ and per vessel class $v$. A round-trip service uses arcs $(i -> j)$ and
$(j -> i)$, with operating cost:

$
c_s = g^v_(i j) + g^v_(j i) + f_v
$

where $g^v_(i j)$ is the arc sailing cost and $f_v$ the fixed weekly service cost for vessel
class $v$. This gives $binom(|N|, 2) times |V|$ initial columns — a feasible starting pool
that covers all direct connections.

== Pricing Problem

The pricing problem finds a new service (a directed cycle over a subset of ports) with
negative reduced cost. Given dual variables $pi^v_(i j)$ (capacity-linking constraints) and
$sigma_v$ (fleet-availability constraints), the reduced cost of a candidate service $s$ with
vessel class $v$ is:

$
overline(c)_s = c_s + sum_((i,j) in A) g^v_(i j) z^s_(i j)
  - sum_((i,j) in A) pi^v_(i j) u^s_(i j)
  - sigma_v m^s_v
$

A service with $overline(c)_s < 0$ can improve the current LP solution and is added to the
column pool.

=== Decision Variables

The pricing model uses the following variables:

- $z_(a,v) in {0,1}$: arc $a$ is used by the service with vessel class $v$
- $h_v in {0,1}$: vessel class $v$ is selected for this service
- $w_(i,v) in {0,1}$: port $i$ is visited by the service with vessel class $v$
- $"depot"_(i,v) in {0,1}$: port $i$ is the depot (cycle root) for vessel class $v$
- $t_(i,v) in [0, |N|]$: MTZ sequencing variable

=== Constraints

#constraint("Vessel class selection")[
  Exactly one vessel class is chosen for the new service:
  $ sum_(v in V) h_v = 1 $
  This ensures the pricing problem generates a single-class service in each iteration.
]

#constraint("Depot selection")[
  Exactly one depot is selected among visited ports for the chosen vessel class:
  $ sum_(i in N) "depot"_(i,v) = h_v quad forall v in V $
  The depot acts as the cycle-breaking node for the MTZ sub-tour elimination constraints.
]

#constraint("Depot among visited ports")[
  The depot must be a visited port:
  $ "depot"_(i,v) <= w_(i,v) quad forall i in N, v in V $
]

#constraint("Arc usage restricted to selected class")[
  Arcs may only be used for the selected vessel class:
  $ z_(a,v) <= h_v quad forall a in A, v in V $
]

#constraint("Flow conservation")[
  Each visited port has equal in- and out-degree (the service forms a cycle):
  $ sum_(j: (i,j) in A) z_((i,j),v) = sum_(j: (j,i) in A) z_((j,i),v) quad forall i in N, v in V $
]

#constraint("Outgoing degree equals visit indicator")[
  A port is visited if and only if the service departs from it:
  $ sum_(j: (i,j) in A) z_((i,j),v) = w_(i,v) quad forall i in N, v in V $
]

#constraint("Maximum visited ports")[
  The service may visit at most $l_v$ ports:
  $ sum_(i in N) w_(i,v) <= l_v quad forall v in V $
]

#constraint("Non-trivial service")[
  A service must use at least two arcs (a single arc is not a valid round trip):
  $ sum_(a in A) z_(a,v) >= 2 h_v quad forall v in V $
]

#constraint("MTZ sub-tour elimination (provided)")[
  The depot-aware MTZ constraints prevent disconnected sub-tours. These were provided
  in the template and use the sequencing variable $t_(i,v)$ together with $"depot"_(i,v)$
  to enforce a valid ordering of visited ports along the service cycle.
]

== Solution Printing

#todo[
  Briefly describe the `print_used_services` function:
  how do you identify active services from `master_result.y`,
  and what information do you print?
]

= Results

== Experimental Setup

Both instances were solved using column generation with a maximum of 20 iterations,
followed by an integer master solve on the generated column pool. All experiments were run
on a single machine.

#todo[
  Fill in your machine specs (CPU, RAM) and Julia / HiGHS version.
]

== Summary Table

The table below is auto-generated by the Julia code after each run (saved to
`results_table.typ`). Re-run `main.jl` on both instances to populate it.

#include("../results_table.typ")

== Solution Visualisation

The figures below show the active services in the final integer solution for each instance.
Each colour represents one service; arc labels show the sailing cost in thousands of USD. 

#grid(
  columns: 2,
  gutter: 10pt,
  figure(
    image("../med5_instance_solution.svg", width: 100%),
    caption: [Active services — med5 instance (5 ports)],
  ),
  figure(
    image("../med8_cg_teaching_v1_solution.svg", width: 100%),
    caption: [Active services — med8 instance (8 ports)],
  ),
)

== Discussion

#todo[
  Answer the following questions in a short paragraph each:
  - How does the objective value change across CG iterations? Does it converge quickly?
  - Do the generated columns look reasonable (do routes make geographic sense)?
  - How does solution quality differ between med5 and med8?
  - What are the limitations of the heuristic approach (CG + integer master without branching)?
]

= Conclusion

#todo[
  Summarise your findings in 3–5 sentences:
  what did you implement, what did you observe, and what would you improve?
]

#bibliography("refs.bib", title: "References", style: "ieee")

#pagebreak()

= Appendix: Instance Descriptions <appendix>
== med5 Instance

The med5 instance is a reduced teaching instance with *5 Mediterranean ports*, used for
fast prototyping and debugging of the column generation framework.
#grid(
  align: center,
  columns: 2,
  gutter: 10pt,
  table(
    columns: (auto, auto, auto),
    stroke: 0.5pt,
    align: (left, left, left),
    table.header([*ID*], [*Port Name*], [*Country*]),
    [ALG], [Algeciras], [Spain],
    [VAL], [Valencia],  [Spain],
    [BAR], [Barcelona], [Spain],
    [PIR], [Piraeus],   [Greece],
    [PSD], [Port Said], [Egypt],
  )
 ,table(
    columns: (auto, auto, auto, auto),
    stroke: 0.5pt,
    align: (left, center, center, center),
    table.header([*Vessel Class*], [*Capacity (TEU)*], [*Fixed cost (\$/arc)*], [*Variable cost (\$/nm)*]),
    [V4000], [4 000], [\$25 000], [\$120],
    [V2000], [2 000], [\$18 000], [\$85],
  )
)

Fleet availability: 3 × V4000, 4 × V2000. Arc sailing cost follows:
$c^v_(i j) = f_v + r_v dot d_(i j)$
where $f_v$ is the fixed cost per arc leg and $r_v$ the variable rate per nautical mile.

The instance contains 10 commodities (origin–destination pairs with TEU demand) covering
routes between the 5 ports. The full undirected distance matrix has 10 entries; the directed
arc set $A$ contains 20 arcs (both directions for each pair).

== Med5 Solution Output
#text(size: 8pt)[
// code block here
```jl
=== Final Integer Master Solve (Heuristic) ===
Running HiGHS 1.14.0 (git hash: 7df0786de3): Copyright (c) 2026 under Apache 2.0 license terms
Using BLAS: blastrampoline-5 
MIP has 92 rows; 6030 cols; 18116 nonzeros; 30 integer variables (30 binary)
Coefficient ranges:
  Matrix  [1e+00, 4e+03]
  Cost    [9e+04, 9e+05]
  Bound   [1e+00, 1e+00]
  RHS     [3e+00, 1e+03]
Presolving model
92 rows, 6030 cols, 18116 nonzeros 0s
92 rows, 430 cols, 1316 nonzeros 0s
92 rows, 430 cols, 1316 nonzeros 0s
Presolve reductions: rows 92(-0); columns 430(-5600); nonzeros 1316(-16800) 
Objective function is integral with scale 0.01

Solving MIP model with:
   92 rows
   430 cols (30 binary, 0 integer, 0 implied int., 400 continuous, 0 domain fixed)
   1316 nonzeros

Src: B => Branching; C => Central rounding; F => Feasibility pump; H => Heuristic;
     I => Shifting; J => Feasibility jump; L => Sub-MIP; P => Empty MIP; R => Randomized rounding;
     S => Solve LP; T => Evaluate node; U => Unbounded; X => User solution; Y => HiGHS solution;
     Z => ZI Round; l => Trivial lower; p => Trivial point; u => Trivial upper; z => Trivial zero

        Nodes      |    B&B Tree     |            Objective Bounds              |  Dynamic Constraints |       Work      
Src  Proc. InQueue |  Leaves   Expl. | BestBound       BestSol              Gap |   Cuts   InLp Confl. | LpIters     Time

 J       0       0         0   0.00%   -inf            2741000            Large        0      0      0         0     0.0s
         0       0         0   0.00%   618186.6        2741000           77.45%        0      0      8        94     0.0s
 L       0       0         0   0.00%   684064.631333   1004800           31.92%      563     13      8       245     0.1s
        44       0        22 100.00%   1004800         1004800            0.00%      896     32    296     10331     0.5s

Solving report
  Status            Optimal
  Primal bound      1004800
  Dual bound        1004800
  Gap               0% (tolerance: 0.01%)
  P-D integral      0.1816757122
  Solution status   feasible
                    1004800 (objective)
                    0 (bound viol.)
                    0 (int. viol.)
                    0 (row viol.)
  Timing            0.51
  Max sub-MIP depth 2
  Nodes             44
  Repair LPs        0
  LP iterations     10331
                    6771 (strong br.)
                    225 (separation)
                    1315 (heuristics)
✓ Integer master solved. Objective value: $1.0048e6
running print_used_services...

=== Used Services in Final Solution ===
Service ID: init_10
  Vessel Class: V2000
  Arcs: [("BAR", "VAL"), ("VAL", "BAR")]
  Operating Cost: $93200.0
Service ID: pr_29
  Vessel Class: V4000
  Arcs: [("ALG", "VAL"), ("VAL", "PSD"), ("BAR", "PIR"), ("PIR", "ALG"), ("PSD", "BAR")]
  Operating Cost: $911600.0
  Total Cost: $1.0048e6

=== Solution Verification ===
✓ Solution is FEASIBLE
  ✓ All constraints satisfied (flow balance, capacity, fleet, integrality).
```
]

== med8 Instance

The med8 instance extends med5 with *8 Mediterranean ports*, adding three northern
Mediterranean hubs. It serves as the main evaluation instance.

#grid(
  align: center,
  columns: 2,
  gutter: 10pt,
  table(
    columns: (auto, auto, auto),
    stroke: 0.5pt,
    align: (left, left, left),
    table.header([*ID*], [*Port Name*], [*Country*]),
    [ALG], [Algeciras],    [Spain],
    [VAL], [Valencia],     [Spain],
    [BAR], [Barcelona],    [Spain],
    [MRS], [Marseille-Fos],[France],
    [GEN], [Genoa],        [Italy],
    [GIO], [Gioia Tauro],  [Italy],
    [PIR], [Piraeus],      [Greece],
    [PSD], [Port Said],    [Egypt],
  )
,table(
    columns: (auto, auto, auto, auto),
    stroke: 0.5pt,
    align: (left, center, center, center),
    table.header([*Vessel Class*], [*Capacity (TEU)*], [*Fixed cost (\$/arc)*], [*Variable cost (\$/nm)*]),
    [V4000], [4 000], [\$25 000], [\$120],
    [V2000], [2 000], [\$18 000], [\$85],
  )

)


Fleet availability: 3 × V4000, 4 × V2000 (same as med5). The directed arc set contains
56 arcs ($8 times 7$ directed pairs). Initial column pool size: $binom(8,2) times 2 = 56$ columns.


== med8 Solution Output

#text(size: 8pt)[
```jl
=== Final Integer Master Solve (Heuristic) ===
Running HiGHS 1.14.0 (git hash: 7df0786de3): Copyright (c) 2026 under Apache 2.0 license terms
Using BLAS: blastrampoline-5 
MIP has 242 rows; 68172 cols; 204584 nonzeros; 76 integer variables (76 binary)
Coefficient ranges:
  Matrix  [1e+00, 4e+03]
  Cost    [9e+04, 1e+06]
  Bound   [1e+00, 1e+00]
  RHS     [3e+00, 1e+03]
Presolving model
242 rows, 68172 cols, 204584 nonzeros 0s
242 rows, 1868 cols, 5672 nonzeros 0s
242 rows, 1868 cols, 5672 nonzeros 0s
Presolve reductions: rows 242(-0); columns 1868(-66304); nonzeros 5672(-198912) 
Objective function is integral with scale 0.01

Solving MIP model with:
   242 rows
   1868 cols (76 binary, 0 integer, 0 implied int., 1792 continuous, 0 domain fixed)
   5672 nonzeros

Src: B => Branching; C => Central rounding; F => Feasibility pump; H => Heuristic;
     I => Shifting; J => Feasibility jump; L => Sub-MIP; P => Empty MIP; R => Randomized rounding;
     S => Solve LP; T => Evaluate node; U => Unbounded; X => User solution; Y => HiGHS solution;
     Z => ZI Round; l => Trivial lower; p => Trivial point; u => Trivial upper; z => Trivial zero

        Nodes      |    B&B Tree     |            Objective Bounds              |  Dynamic Constraints |       Work      
Src  Proc. InQueue |  Leaves   Expl. | BestBound       BestSol              Gap |   Cuts   InLp Confl. | LpIters     Time

 J       0       0         0   0.00%   -inf            3210300            Large        0      0      0         0     0.1s
         0       0         0   0.00%   829578.6        3210300           74.16%        0      0      8       587     0.2s
 L       0       0         0   0.00%   999564.382752   1441300           30.65%     5474     64     16      2269     3.1s
        24       2         9  46.29%   999564.382752   1441300           30.65%     5488     54    361     65824     8.2s
 B      25       2        10  46.48%   999564.382752   1431300           30.16%     5490     54    383     65989     8.3s
 T      43       1        18  59.08%   999564.382752   1400600           28.63%     5503     54    703     81377    10.8s
 B      51       1        21  59.29%   999564.382752   1389200           28.05%     5506     54    727     83175    11.1s
       109       3        49  67.33%   1004192.83126   1389200           27.71%     9647    176   1208    129700    16.3s
 T     140       3        65  71.62%   1004192.83126   1380600           27.26%     9655    176   1368    136884    17.0s
       464      13       216  79.17%   1072328.883624  1380600           22.33%    10102    218   2614    181066    22.0s
       807      25       378  80.44%   1082857.718377  1380600           21.57%     9108    210   3951    227507    27.2s
 T    1029      22       485  80.64%   1106980.488191  1317600           15.99%     9048    280   4657    275282    32.3s
      1304      24       621  83.79%   1114197.931643  1317600           15.44%    10652    275   5613    328008    37.4s
      1412      26       673  85.55%   1125460.534866  1317600           14.58%    10538    262   5950    425829    52.2s
      1642      28       787  86.72%   1151202.76746   1317600           12.63%     9432    275   6616    467213    57.3s
      1818      26       876  86.82%   1166910.915608  1317600           11.44%     8998    343   6980    520028    62.3s
      2089      25      1011  87.07%   1201840.529648  1317600            8.79%     9727    375   7835    568051    67.4s
      2239      21      1088  87.42%   1230038.458226  1317600            6.65%    10158    253   8245    602685    72.4s
      2299       0      1127 100.00%   1317449.084396  1317600            0.01%     9715    134   8488    633922    76.3s

Solving report
  Status            Optimal
  Primal bound      1317600
  Dual bound        1317500
  Gap               0.00759% (tolerance: 0.01%)
  P-D integral      14.8146407552
  Solution status   feasible
                    1317600 (objective)
                    0 (bound viol.)
                    0 (int. viol.)
                    0 (row viol.)
  Timing            76.27
  Max sub-MIP depth 4
  Nodes             2299
  Repair LPs        0
  LP iterations     633922
                    175942 (strong br.)
                    28453 (separation)
                    85290 (heuristics)
✓ Integer master solved. Objective value: $1.3176e6
running print_used_services...

=== Used Services in Final Solution ===
Service ID: init_16
  Vessel Class: V2000
  Arcs: [("BAR", "VAL"), ("VAL", "BAR")]
  Operating Cost: $93200.0
Service ID: init_17
  Vessel Class: V4000
  Arcs: [("BAR", "MRS"), ("MRS", "BAR")]
  Operating Cost: $145400.0
Service ID: init_48
  Vessel Class: V2000
  Arcs: [("GIO", "PIR"), ("PIR", "GIO")]
  Operating Cost: $154400.0
Service ID: pr_63
  Vessel Class: V4000
  Arcs: [("ALG", "BAR"), ("BAR", "PSD"), ("MRS", "GEN"), ("GEN", "PIR"), ("PIR", "ALG"), ("PSD", "MRS")]
  Operating Cost: $924600.0
  Total Cost: $1.3176e6

=== Solution Verification ===
✓ Solution is FEASIBLE
  ✓ All constraints satisfied (flow balance, capacity, fleet, integrality).
```
]

