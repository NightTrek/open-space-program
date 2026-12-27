; One fixed expected intake and an arbitrary bundle prefix. The four IDs
; are equality symbols. The parser supplies shape and the Boolean result.
(set-logic QF_LIA)
(declare-const base Int)
(declare-const head Int)
(declare-const tree Int)
(declare-const attempt Int)
(declare-const row-base Int)
(declare-const row-head Int)
(declare-const row-tree Int)
(declare-const row-attempt Int)
(declare-const shape Bool)
(declare-const mode Int)
(declare-const passed Bool)
(define-fun valid () Bool (and shape (<= 0 mode 2)))
(define-fun revision () Bool
  (and (= base row-base) (= head row-head) (= tree row-tree)))
(define-fun current () Bool (and valid revision (= attempt row-attempt)))
(define-fun count ((b Bool)) Int (ite b 1 0))

; h, r and s are current receipt counts. The failed flag is true when
; any current mode failed. The reference separately counts every input
; (n) and the successful matches for each required mode (ph, pr, ps).
(declare-const h Int)
(declare-const r Int)
(declare-const s Int)
(declare-const failed Bool)
(declare-const stale Int)
(declare-const malformed Int)
(declare-const n Int)
(declare-const ph Int)
(declare-const pr Int)
(declare-const ps Int)
(define-fun accounts ((a Int) (b Int) (c Int) (f Bool) (old Int) (bad Int)
                      (total Int) (pa Int) (pb Int) (pc Int)) Bool
  (and (<= 0 pa a) (<= 0 pb b) (<= 0 pc c) (>= old 0) (>= bad 0)
       (= total (+ a b c old bad))
       (= f (< (+ pa pb pc) (+ a b c)))))
(assert (accounts h r s failed stale malformed n ph pr ps))
(define-fun add ((m Int)) Int (count (and current (= mode m))))
(define-fun good ((m Int)) Int
  (count (and shape passed (= mode m) (= row-base base) (= row-head head)
              (= row-tree tree) (= row-attempt attempt))))
(define-fun h1 () Int (+ h (add 0)))
(define-fun r1 () Int (+ r (add 1)))
(define-fun s1 () Int (+ s (add 2)))
(define-fun f1 () Bool (or failed (and current (not passed))))
(define-fun old1 () Int (+ stale (count (and valid (not current)))))
(define-fun bad1 () Int (+ malformed (count (not valid))))

; Check the empty prefix and the induction step under a feasible hypothesis.
(echo "accounting-step")
(push 1)
(check-sat)
(assert (not (and (accounts 0 0 0 false 0 0 0 0 0 0)
                  (accounts h1 r1 s1 f1 old1 bad1 (+ n 1)
                            (+ ph (good 0)) (+ pr (good 1)) (+ ps (good 2))))))
(check-sat)
(pop 1)

(define-fun complete ((a Int) (b Int) (c Int) (f Bool) (old Int) (bad Int)) Bool
  (and (= a 1) (= b 1) (= c 1) (not f) (= old 0) (= bad 0)))
(define-fun before () Bool (complete h r s failed stale malformed))
(define-fun after () Bool (complete h1 r1 s1 f1 old1 bad1))
(define-fun exact () Bool (and (= n 3) (> ph 0) (> pr 0) (> ps 0)))
(echo "exact-bundle")
(push 1)
(assert (and before exact))
(check-sat)
(pop 1)
(push 1)
(assert (distinct before exact))
(check-sat)
(pop 1)

; Missing evidence can arrive later. In contrast, bad evidence or a
; duplicate persists in every extension of the same bundle.
(define-fun invalid ((a Int) (b Int) (c Int) (f Bool) (old Int) (bad Int)) Bool
  (or (> a 1) (> b 1) (> c 1) f (> old 0) (> bad 0)))
(echo "invalidation")
(push 1)
(assert (or (invalid h r s failed stale malformed) (not current) (not passed)
            (and (= mode 0) (> h 0)) (and (= mode 1) (> r 0)) (and (= mode 2) (> s 0))))
(push 1)
(assert (and before current (not passed)))
(check-sat)
(pop 1)
(assert (or after (not (invalid h1 r1 s1 f1 old1 bad1))))
(check-sat)
(pop 1)

; A valid old result arriving during a new intake changes only stale.
(echo "superseded")
(push 1)
(assert (and valid (or (distinct row-base base) (distinct row-head head)
                       (distinct row-tree tree) (distinct row-attempt attempt))))
(check-sat)
(assert (or after (distinct h1 h) (distinct r1 r) (distinct s1 s) (distinct f1 failed)
            (distinct bad1 malformed) (distinct old1 (+ stale 1))))
(check-sat)
(pop 1)

; The retry has two fresh successes. The previous run supplies mode 2.
(assert (and (= n 2) (= ph 1) (= pr 1) (= mode 2) valid passed revision))
(echo "ignore-attempt-witness")
(push 1)
(assert (distinct row-attempt attempt))
(assert (and (not after) (complete h r (+ s 1) failed stale malformed)))
(check-sat)
(pop 1)

; If a caller recycles the identifier, even the full check admits the mix.
(echo "reuse-attempt-witness")
(assert (and (= row-attempt attempt) after))
(check-sat)
