// pseudocode.typ — Stowage Planning MIP: objective and constraints
// Include with: #include "pseudocode.typ"

// ── Task 1 ───────────────────────────────────────────────────────────────────
#figure(
  kind: "algorithm",
  supplement: [Algorithm],
  caption: [Stowage Planning MIP — Task 1 (Makespan Minimisation)],
  block(
    stroke: 0.5pt + luma(120),
    radius: 4pt,
    inset: (x: 14pt, y: 10pt),
    width: 100%,
    align(left)[
      *Input:* containers $cal(C)$; ship $(cal(B), cal(S), cal(K))$;
      crane splits $cal(B)_1, cal(B)_2$; weights $W_c$; times $T_(b c)$;
      ports $d_c$; reefer flags $r_c$; coordinates $ell_i, tau_j$;
      limits $"LLCG" = 3$, $"LTCG" = 0.07$ \
      *Output:* $x_(i j k c) in {0,1}$, makespan $M >= 0$

      #v(0.4em)
      #line(length: 100%, stroke: 0.3pt)
      #v(0.2em)

      *Minimise* $M$

      #v(0.3em)
      *Subject to:*

      #pad(left: 1.2em)[
        $sum_(i in cal(B)) sum_(j in cal(S)) sum_(k in cal(K)) x_(i j k c) = 1
          quad forall c in cal(C)$
        #h(1fr) _(C1: each container placed exactly once)_ \

        $sum_(c in cal(C)) x_(i j k c) <= 1
          quad forall i in cal(B), j in cal(S), k in cal(K)$
        #h(1fr) _(C2: cell capacity)_ \

        $sum_(c) x_(i j k c) <= sum_(c) x_(i j (k-1) c)
          quad forall i, j, k >= 2$
        #h(1fr) _(C3: support — no floating containers)_ \

        $x_(i j k c) + x_(i j k' c') <= 1
          quad forall c, c': W_c > W_(c'), forall i, j, k > k'$
        #h(1fr) _(C4: heavier containers below lighter)_ \

        $x_(i j k c) <= R_(i j k)
          quad forall c: r_c = 1, forall i, j, k$
        #h(1fr) _(C5: reefer containers in powered cells only)_ \

        $-"LLCG" dot sum_c W_c
          <= sum_(i,j,k,c) ell_i W_c x_(i j k c)
          <= "LLCG" dot sum_c W_c$
        #h(1fr) _(C6: LCG balance)_ \

        $-"LTCG" dot sum_c W_c
          <= sum_(i,j,k,c) tau_j W_c x_(i j k c)
          <= "LTCG" dot sum_c W_c$
        #h(1fr) _(C7: TCG balance)_ \

        $sum_(i in cal(B)_1, j, k, c) T_(i c) x_(i j k c) <= M$
        #h(1fr) _(C8a: QC1 loading time $<=$ makespan)_ \

        $sum_(i in cal(B)_2, j, k, c) T_(i c) x_(i j k c) <= M$
        #h(1fr) _(C8b: QC2 loading time $<=$ makespan)_ \

        $x_(i j k c) in {0,1} quad forall i,j,k,c; quad M >= 0$
        #h(1fr) _(C9: domains)_
      ]
    ]
  )
) <alg1>

// ── Task 2 extension ─────────────────────────────────────────────────────────
#figure(
  kind: "algorithm",
  supplement: [Algorithm],
  caption: [Stowage Planning MIP — Task 2 Extension (Overstowage)],
  block(
    stroke: 0.5pt + luma(120),
    radius: 4pt,
    inset: (x: 14pt, y: 10pt),
    width: 100%,
    align(left)[
      *Additional variable:* $o_c in {0,1}$ — 1 if container $c$ is overstowing

      #v(0.3em)
      *Revised objective:*
      #pad(left: 1.2em)[
        $min quad M + 30 dot sum_(c in cal(C)) o_c$
      ]

      #v(0.3em)
      *Additional constraint:*
      #pad(left: 1.2em)[
        $o_c >= x_(i j k c) + x_(i j k' c') - 1
          quad forall c, c': d_(c') prec d_c, forall i, j, k > k'$
        #h(1fr) _(C10: overstowage indicator)_ \
        $o_c in {0,1} quad forall c in cal(C)$
        #h(1fr) _(domain)_
      ]
    ]
  )
) <alg2>

// ── Task 3 extension ─────────────────────────────────────────────────────────
#figure(
  kind: "algorithm",
  supplement: [Algorithm],
  caption: [Stowage Planning MIP — Task 3 Extension (Port Diversity)],
  block(
    stroke: 0.5pt + luma(120),
    radius: 4pt,
    inset: (x: 14pt, y: 10pt),
    width: 100%,
    align(left)[
      *Additional variable:* $q_(i j p) in {0,1}$ — 1 if port $p$ appears in column $(i,j)$

      #v(0.3em)
      *Revised objective:*
      #pad(left: 1.2em)[
        $min quad M + alpha sum_(i in cal(B)) sum_(j in cal(S)) sum_(p in cal(P)) q_(i j p)$
        #h(1em) $(alpha in {10, 30, 60}$ tested$)$
      ]

      #v(0.3em)
      *Additional constraint:*
      #pad(left: 1.2em)[
        $q_(i j p) >= x_(i j k c)
          quad forall c: d_c = p, forall k, i, j$
        #h(1fr) _(C11: port presence per column)_ \
        $q_(i j p) in {0,1} quad forall i, j, p$
        #h(1fr) _(domain)_
      ]
    ]
  )
) <alg3>
