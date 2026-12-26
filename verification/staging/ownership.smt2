; Local induction obligations for the finite-tree proof in README.md.
; Owner 0 is the continuing body within this one stage. A positive
; owner denotes an earlier output, labelled by its cut vertex.
(set-logic QF_LIRA)
(declare-const c Int)
(assert (> c 0))

; old = nearest already processed cut, or 0
; visit = reached by live child traversal from the current cut c
; goal = nearest cut if c is now also marked
(define-fun matches ((old Int) (visit Bool) (goal Int)) Bool
  (and (>= old 0) (distinct old c)
       (=> visit (= old 0))
       (= goal (ite visit c old))))

; A release never cuts the root.
(echo "staging-root")
(push 1)
(check-sat)
(assert (not (matches 0 false 0)))
(check-sat)
(pop 1)

; Parent hypothesis for a step to any non-root vertex x. No marked
; ancestor precedes c because strict descendants are processed first.
(declare-const parent Int)
(declare-const reached Bool)
(declare-const expected Int)
(declare-const x Int)
(declare-const marked Bool)
(assert (matches parent reached expected))
(assert (and (> x 0) (distinct x parent) (distinct x expected)))
(assert (=> (= x c) (and (not marked) (= parent 0) (not reached))))
(define-fun prior () Int (ite marked x parent))
(define-fun next () Int (ite (or marked (= x c)) x expected))
(define-fun seen () Bool (or (= x c) (and reached (= prior 0))))

(echo "staging-step")
(push 1)
(check-sat)
(assert (not (matches prior seen next)))
(check-sat)
(pop 1)

; An arbitrary part initially occurs once. If it was emitted earlier
; that copy persists. Otherwise a single copy stays or travels.
; kg is its remaining stock for any one resource, zero for a dry part.
(declare-const kg Real)
(assert (>= kg 0))
(define-fun earlier () Bool (distinct prior 0))
(define-fun stay () Bool (and (not earlier) (not seen)))
(define-fun count ((b Bool)) Int (ite b 1 0))
(define-fun share ((b Bool)) Real (ite b kg 0.0))
(echo "staging-transfer")
(push 1)
(check-sat)
(assert (not (and
  (= 1 (+ (count earlier) (count stay) (count seen)))
  (= kg (+ (share earlier) (share stay) (share seen)))
  (= stay (= next 0))
  (= seen (= next c))
  (=> earlier (= next prior)))))
(check-sat)
(pop 1)

; A stale child index by itself still leads from c into an earlier
; output. Visiting without the live-membership test assigns x twice.
(echo "stale-link-witness")
(assert (and reached marked))
(define-fun stale () Bool (or (= x c) reached))
(assert (and (not (matches prior stale next))
             (= 2 (+ (count earlier) (count stay) (count stale)))))
(check-sat)
