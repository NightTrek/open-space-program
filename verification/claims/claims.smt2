; Two independent, quantifier-free encodings. Each unsat query negates a claim.
(set-logic ALL)

; Each normalized component is an integer symbol. Depth and alphabet are unbounded.
(define-sort Path () (Seq Int))
(declare-const held Path)
(declare-const asked Path)
(declare-const row Path)
(declare-const leaf Bool)
(assert (> (seq.len held) 0))
(assert (> (seq.len asked) 0))

(define-fun comparable () Bool (or (seq.prefixof held asked) (seq.prefixof asked held)))
; Every nonempty held prefix is indexed. Only its endpoint is marked as a leaf.
(define-fun present ((p Path) (l Bool)) Bool
  (and (> (seq.len p) 0) (seq.prefixof p held) (= l (= p held))))
; An internal request prefix queries leaf=1. The endpoint queries both leaf values.
(define-fun hits ((p Path) (l Bool)) Bool
  (and (present p l) (seq.prefixof p asked) (or (= p asked) l)))

(echo "P1 no false positives")
(push)
(assert (hits row leaf))
(assert (not comparable))
(check-sat)
(pop)

(echo "P2 one of the endpoints witnesses every overlap")
(push)
(assert comparable)
(assert (not (or (hits held true) (hits asked (= asked held)))))
(check-sat)
(pop)

(echo "C1 dropping the leaf filter admits false positives")
(push)
(assert (present row leaf))
(assert (seq.prefixof row asked))
(assert (not comparable))
(check-sat)
(pop)

; A record is an immutable claim including the scope at reservation. Distinct
; records can carry the same task key. The board contains arbitrary records.
(declare-sort Claim 0)
(declare-fun task (Claim) Int)
(declare-fun owner (Claim) Int)
(declare-fun touches (Claim Claim) Bool)
(declare-fun live (Claim) Bool)
(define-fun conflict ((x Claim) (y Claim)) Bool
  (or (= (task x) (task y)) (touches x y) (touches y x)))

(declare-const a Claim)
(declare-const b Claim)
(declare-const candidate Claim)
(declare-const grant Bool)
(declare-const release Bool)
(declare-const key Int)
(declare-const label Int)
(assert (distinct a b))
(assert (not (and grant release)))
; No change on rejection or rollback. The empty board is safe by definition.
(define-fun after ((x Claim)) Bool
  (or (and grant (= x candidate))
      (and (live x) (not (and release (= (task x) key) (= (owner x) label))))))
(define-fun checked ((x Claim)) Bool
  (=> (and grant (live x)) (not (conflict x candidate))))
(define-fun unsafe () Bool (and (after a) (after b) (conflict a b)))

; Pair instance of the pre-state invariant. Each admitted grant has checked
; every prior holder. Only these instances are needed for the induction step.
(assert (not (and (live a) (live b) (conflict a b))))
(assert (checked candidate))
(assert (checked b))
(push)
(assert (checked a))
(echo "P3 one serial step preserves exclusion")
(push)
(assert unsafe)
(check-sat)
(pop)

(echo "P4 no different label can lose its claim")
(push)
(assert (live a))
(assert (distinct label (owner a)))
(assert (not (after a)))
(check-sat)
(pop)

(echo "C2 grant of a disjoint second record is possible")
(push)
(assert (and grant (live a) (= candidate b) (after a) (after b)))
(check-sat)
(pop)
(pop)

(echo "C3 omitting one incumbent check breaks exclusion")
(push)
(assert (and grant (live a) (= candidate b) (distinct (task a) (task b))))
(assert unsafe)
(check-sat)
(pop)
