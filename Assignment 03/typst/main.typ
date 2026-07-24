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
of the problem, avoiding the need to enumerate all possible services in advance. The full Julia
implementation is available at #link("https://github.com/nelebertling/26_PhDCourse.git").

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

To seed the restricted master problem I generate one direct round-trip service per undirected
port pair $(i, j)$ and per vessel class $v$. A round-trip service uses arcs $(i -> j)$ and
$(j -> i)$, with operating cost:

$
c_s = c^v_(i j) + c^v_(j i) + f_v
$

where $c^v_(i j)$ is the arc sailing cost and $f_v$ the fixed weekly service cost for vessel
class $v$. This gives $binom(|N|, 2) times |V|$ initial columns, a feasible starting pool
that covers all direct connections (20 columns for med5, 56 for med8).

== Pricing Problem

The pricing problem finds a new service (a directed cycle over a subset of ports) with
negative reduced cost. Given dual variables $pi^v_(i j)$ (capacity-linking constraints) and
$sigma_v$ (fleet-availability constraints), the reduced cost of a candidate service $s$ with
vessel class $v$ is:

$
overline(c)_s = c_s + sum_((i,j) in A) c^v_(i j) z^s_(i j)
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

The `print_used_services` function reports the final integer solution. It iterates over the
column pool and treats a service $s$ as active when its activation value $y_s$ (stored in
`master_result.y`) exceeds a small tolerance ($10^(-6)$). For each active service it prints
the service id, the vessel class, the ordered list of arcs forming the cycle, and the
operating cost, and it accumulates the total cost of all active services as a check against
the reported objective value.

= Results

== Experimental Setup

Both instances were solved using column generation with a maximum of 20 iterations,
followed by an integer master solve on the generated column pool. All experiments were run using
Julia 1.12 and HiGHS 1.14.0 as the LP and MIP solver.

== Summary Table

The table below is auto-generated by the Julia code after each run (saved to
`results_table.typ`).

#include("../results_table.typ")

Both instances are solved to optimality on the generated column pool (med5 in 13.6 s,
med8 in 82.2 s). Note the large gap between the LP relaxation of the restricted master
(\$618k for med5, \$842k for med8) and the final integer objective (\$1.005M and \$1.318M).
Integrality together with the limited column pool makes the deployable solution
substantially more expensive than the continuous lower bound.

== Solution Visualisation

The figures below show the active services in the final integer solution for each instance.
Each colour represents one service. Arc labels show the sailing cost in thousands of USD.

#grid(
  columns: 2,
  gutter: 10pt,
  figure(
    image("../med5_instance_solution.svg", width: 100%),
    caption: [Active services, med5 instance (5 ports)],
  ),
  figure(
    image("../med8_cg_teaching_v1_solution.svg", width: 100%),
    caption: [Active services, med8 instance (8 ports)],
  ),
)

== Discussion

*Convergence.* On med5 the column generation loop terminates after 11 iterations once no
service with negative reduced cost remains, so the LP relaxation of the restricted master
converges to \$618k. On med8 the loop instead hits the 20-iteration cap. Improving columns
were still being found, so the reported LP bound (\$842k) is not the fully converged relaxation
and additional iterations could tighten it further.

*Quality of the generated columns.* The pricing model returns multi-port cyclic services that
are geographically sensible. The med5 solution combines a short BAR–VAL shuttle with one large
V4000 loop ALG–VAL–PSD–BAR–PIR–ALG that ties the western port (Algeciras) to the eastern
Mediterranean (Piraeus, Port Said). The med8 solution similarly mixes three short shuttles with
one V4000 mainline loop ALG–BAR–PSD–MRS–GEN–PIR–ALG spanning the western, northern, and eastern
clusters. These patterns match the hub-and-shuttle structure one expects from a liner network.

*med5 versus med8.* med5 is small enough to converge and solve in a few seconds. med8 is
markedly harder. The pricing MIP and the integer master grow quickly (the integer master has
about 68k columns before presolve), the CG loop does not converge within the iteration cap, and
the integer solve takes an order of magnitude longer (82 s versus 14 s). Both solutions are
optimal over their respective column pools.

*Limitations of the heuristic.* Solving the integer master only over the generated columns,
without branch-and-price, means the result is optimal for the restricted pool but not
provably optimal for the full problem. The wide LP-to-integer gap (roughly 56–62%) reflects
this. The true integer optimum may require columns that were never priced, especially for med8
where CG stopped early. A full branch-and-price scheme, or simply a larger iteration budget and
column pool, would close part of this gap at the cost of more computation.

= Conclusion

I implemented the three missing pieces of the column generation framework: a round-trip
initialisation, the pricing MIP that generates cyclic services with negative reduced cost, and
the routine that reports the active services and total cost. The approach produces feasible,
geographically reasonable liner networks and solves both instances to optimality on the
generated column pool, at \$1.005M for med5 and \$1.318M for med8. The main limitation is that
column generation followed by a single integer master solve is a heuristic. Without
branch-and-price the integer solution is optimal only over the priced columns, and the large
gap to the LP relaxation shows there is room to improve. The most valuable extensions would be
a proper branch-and-price scheme and a larger CG iteration budget so that med8 can fully
converge.

= Declaration on the Use of AI Tools

In preparing this assignment I used Claude (Anthropic) as a support tool. It assisted me
with refining the report text and with coding the visualisations and result tables. I
reviewed and verified all code and results myself and take full responsibility for the
content of this work.
