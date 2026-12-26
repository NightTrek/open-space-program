; Exact local identities for a fixed origin and positive, constant mu.
; The README covers differentiability, conic parametrisation and
; correspondence to the implementation outside the solver.
(set-logic QF_NRA)
(declare-const x Real)
(declare-const y Real)
(declare-const z Real)
(declare-const u Real)
(declare-const v Real)
(declare-const w Real)
(define-fun wedge ((p Real) (q Real) (s Real) (t Real)) Real
  (- (* p t) (* q s)))

; p' = (u,v,w), v' = -k p, r = |p| > 0, k = mu/r^3.
; The potential derivative mu r'/r^2 is k r r'.
(echo "coast-flow")
(push 1)
(declare-const r Real)
(declare-const dr Real)
(declare-const mu Real)
(declare-const k Real)
(assert (and (> mu 0) (> r 0) (= (* k r r r) mu)))
(assert (= (* r r) (+ (* x x) (* y y) (* z z))))
(assert (= (* r dr) (+ (* x u) (* y v) (* z w))))
(define-fun ax () Real (- (* k x)))
(define-fun ay () Real (- (* k y)))
(define-fun az () Real (- (* k z)))
(check-sat)
(assert (not (and
  (= 0 (+ (* u ax) (* v ay) (* w az) (* k r dr)))
  (= 0 (+ (wedge y z ay az) (wedge v w v w)))
  (= 0 (+ (wedge z x az ax) (wedge w u w u)))
  (= 0 (+ (wedge x y ax ay) (wedge u v u v))))))
(check-sat)
(pop 1)

; For any two coordinate indices, their signed area scales by the
; determinant of the state transfer. Apply to xy, yz and zx.
(echo "coast-area")
(push 1)
(declare-const f Real)
(declare-const g Real)
(declare-const df Real)
(declare-const dg Real)
(define-fun pos ((a Real) (b Real)) Real (+ (* f a) (* g b)))
(define-fun vel ((a Real) (b Real)) Real (+ (* df a) (* dg b)))
(check-sat)
(assert (not (= (wedge (pos x u) (pos y v) (vel x u) (vel y v))
                 (* (wedge f g df dg) (wedge x y u v)))))
(check-sat)
(pop 1)

; Ellipse branch of Orbit.ellipse, with exact time and radius relations.
; s,c stand for sin and cos of the anomaly increment. For velocity in
; units n*a the two rows are [A/r0, B] and [-a*s/(r0*r1), C/r1].
; Expand the determinant and both squared norms, using initial dot
; products p.p = r0^2, p.w = a*b and w.w = (2*a-r0)/r0.
(echo "coast-ellipse")
(push 1)
(declare-const a Real)
(declare-const r0 Real)
(declare-const b Real)
(declare-const s Real)
(declare-const c Real)
(define-fun d () Real (- 1 c))
(define-fun r1 () Real (+ (* r0 c) (* a (+ d (* b s)))))
(define-fun A () Real (- r0 (* a d)))
(define-fun B () Real (+ (* a b d) (* r0 s)))
(define-fun C () Real (- r1 (* a d)))
(assert (and (> a 0) (> r0 0) (> r1 0) (= (+ (* c c) (* s s)) 1)))
(check-sat)
(assert (not (and
  (= (* r0 r1) (+ (* A C) (* a s B)))
  (= (* r0 r1 r1) (+ (* r0 A A) (* 2 A B a b) (* B B (- (* 2 a) r0))))
  (= (* r0 r1 (- (* 2 a) r1))
     (+ (* r0 a a s s) (- (* 2 a a s C b)) (* C C (- (* 2 a) r0)))))))
(check-sat)
(pop 1)

; Same position, same energy, opposite signed angular momentum.
(echo "velocity-sign-witness")
(push 1)
(assert (and (= y 0) (= z (- 1048576)) (= v (- 2048)) (= w 0)))
(assert (= (+ (* v v) (* w w)) (+ (* (- v) (- v)) (* (- w) (- w)))))
(assert (distinct (wedge y z v w) (wedge y z (- v) (- w))))
(check-sat)
(pop 1)

; Rational example with mu=1, dt=1, p=(1,0) and v=(0,2/3).
; Apply a radial half-kick, one drift and a radial half-kick.
(echo "leapfrog-energy-witness")
(define-fun half-u () Real (- (/ 1 2)))
(define-fun initial-v () Real (/ 2 3))
(define-fun X () Real (+ 1 half-u))
(define-fun Y () Real initial-v)
(define-fun R () Real (/ 5 6))
(define-fun U () Real (- half-u (/ X (* 2 R R R))))
(define-fun V () Real (- initial-v (/ Y (* 2 R R R))))
(assert (= (* R R) (+ (* X X) (* Y Y))))
(assert (= initial-v (wedge X Y U V)))
(assert (distinct (- (* initial-v initial-v) 2) (- (+ (* U U) (* V V)) (/ 2 R))))
(check-sat)
