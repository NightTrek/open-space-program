; Optional reference model. Units are kg, kg/s and seconds.
; Free constants range over all reals satisfying the local assertions.
; Each proof first checks that the assumptions admit a state, then
; asks for a state violating the claim. Expect sat followed by unsat.
(set-logic QF_NRA)
(define-fun charge ((stock Real) (requested Real)) Real
  (ite (< requested stock) requested stock))
(define-fun balances ((start Real) (kept Real) (old Real) (now Real)) Bool
  (= (+ kept now) (+ start old)))

; One tank or subset x and all others y, in one active species line.
; extra is any untouched inventory. prior is the accumulated burn meter.
(echo "debit")
(push 1)
(declare-const x Real)
(declare-const y Real)
(declare-const requested Real)
(declare-const extra Real)
(declare-const prior Real)
(define-fun stock () Real (+ x y))
(assert (and (>= x 0) (>= y 0) (> stock 0) (>= requested 0) (>= extra 0) (>= prior 0)))
(define-fun paid () Real (charge stock requested))
(define-fun factor () Real (/ (- stock paid) stock))
(define-fun x1 () Real (* x factor))
(define-fun y1 () Real (* y factor))
(define-fun meter () Real (+ prior paid))
(check-sat)
(assert (not (and
  (<= 0 x1 x) (<= 0 y1 y) (<= 0 paid stock) (<= paid requested)
  (= (* x1 y) (* y1 x))
  (= (+ x1 y1 paid) stock)
  (balances (+ extra stock) (+ extra x1 y1) prior meter)
  (= (= (+ x1 y1) 0) (>= requested stock))
  (= (= (+ x1 y1) stock) (= requested 0)))))
(check-sat)
(pop 1)

; duration() is a fold. The previous lines allow exactly [0, span].
; A new line is active with constant rate, or idle with rate zero.
; trial is arbitrary, so the equivalence characterizes the whole interval.
(echo "first-cutoff")
(push 1)
(declare-const span Real)
(declare-const amount Real)
(declare-const rate Real)
(declare-const trial Real)
(assert (and (>= span 0) (> amount 0) (>= rate 0) (>= trial 0)))
(define-fun stop () Real (ite (> (* rate span) amount) (/ amount rate) span))
(check-sat)
(assert (not (and
  (<= 0 stop span)
  (<= (* rate stop) amount)
  (= (<= trial stop) (and (<= trial span) (<= (* rate trial) amount)))
  (= (< stop span) (> (* rate span) amount))
  (= (= (* rate stop) amount) (>= (* rate span) amount)))))
(check-sat)
(pop 1)

; One strict midpoint step of Propulsion._until_empty. A zero-width
; floating-point split, loop termination and evaluating the demand
; integral in binary64 are outside this real-arithmetic argument.
(echo "bracket")
(push 1)
(declare-const lo Real)
(declare-const hi Real)
(declare-const mid Real)
(declare-const stock Real)
(declare-const rate Real)
(assert (and (> stock 0) (> rate 0) (>= lo 0) (< lo mid hi)
             (< (* lo rate) stock) (>= (* hi rate) stock)))
(define-fun below () Bool (< (* mid rate) stock))
(define-fun low () Real (ite below mid lo))
(define-fun high () Real (ite below hi mid))
(check-sat)
(assert (not (and
  (<= lo low high hi) (< (- high low) (- hi lo))
  (< (* low rate) stock) (>= (* high rate) stock))))
(check-sat)
(pop 1)

; Two engines share oxidizer. u,v are requested total masses after
; integrating the throttle, a,b are the two fuel mass fractions.
; Admissibility is the obligation discharged by duration for constant rates.
(echo "shared-oxidizer")
(push 1)
(declare-const fuelA Real)
(declare-const fuelB Real)
(declare-const ox Real)
(declare-const u Real)
(declare-const v Real)
(declare-const a Real)
(declare-const b Real)
(assert (and (>= fuelA 0) (>= fuelB 0) (>= ox 0)
             (>= u 0) (>= v 0) (< 0 a 1) (< 0 b 1)))
(define-fun A () Real (ite (and (> fuelA 0) (> ox 0)) u 0.0))
(define-fun B () Real (ite (and (> fuelB 0) (> ox 0)) v 0.0))
(define-fun da () Real (* a A))
(define-fun db () Real (* b B))
(define-fun dox () Real (+ (* (- 1 a) A) (* (- 1 b) B)))
(assert (and (<= da fuelA) (<= db fuelB) (<= dox ox)))
(define-fun paid () Real (+ (charge fuelA da) (charge fuelB db) (charge ox dox)))
(check-sat)
(assert (not (and
  (= paid (+ A B))
  (= (+ (- fuelA da) (- fuelB db) (- ox dox) paid) (+ fuelA fuelB ox))
  (=> (= ox 0) (= paid 0))
  (=> (= fuelA 0) (and (= da 0) (= dox (* (- 1 b) B))))
  (=> (= fuelB 0) (and (= db 0) (= dox (* (- 1 a) A)))))))
(check-sat)
(pop 1)

; One stable part ID in a disjoint, complete cut. Sum these terms
; for all IDs (including disabled tanks), or for just one species.
; Budget reconstruction follows the tank, even across a former crossfeed.
(echo "separation")
(push 1)
(declare-const released Bool)
(declare-const dry Real)
(declare-const filled Real)
(declare-const remaining Real)
(assert (and (>= dry 0) (<= 0 remaining filled)))
(define-fun stay ((x Real)) Real (ite released 0.0 x))
(define-fun leave ((x Real)) Real (ite released x 0.0))
(define-fun budgetA () Real (- (stay filled) (stay remaining)))
(define-fun budgetB () Real (- (leave filled) (leave remaining)))
(check-sat)
(assert (not (and
  (= (+ (stay remaining) (leave remaining)) remaining)
  (or (= (stay remaining) 0) (= (leave remaining) 0))
  (>= budgetA 0) (>= budgetB 0)
  (= (+ budgetA budgetB) (- filled remaining))
  (= (+ (stay (+ dry remaining)) (leave (+ dry remaining)) budgetA budgetB)
     (+ dry filled)))))
(check-sat)
(pop 1)

; Last-line-wins error reproduced by check.py --mutant. Reuse the
; debit invariant with a known prior line and replace the increment
; with assignment. This time the counterexample must be satisfiable.
(echo "overwrite-witness")
(define-fun ethanol () Real (charge (/ 5 16) (* 20 (/ 1 64))))
(define-fun oxygen () Real (charge (/ 15 32) (* 30 (/ 1 64))))
(assert (not (balances (/ 15 32) (- (/ 15 32) oxygen) ethanol oxygen)))
(check-sat)
