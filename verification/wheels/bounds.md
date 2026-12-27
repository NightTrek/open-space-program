# Arithmetic behind the wheel comparison

[The checker](check.py) reconstructs the measured vectors as exact fractions. It compares the largest absolute component of each residual with an upper bound for this calculation. Numbers printed in the report are rounded for display.

Assume normal IEEE round-to-nearest arithmetic with no overflow or underflow, binary64 unit roundoff u = 2⁻⁵³ and correctly rounded square root. A product of n relative rounding factors or their reciprocals differs from one by at most γ(n) = nu/(1 − nu). For a sum with cancellation, weight each absolute term by the bound for its longest arithmetic path. These are local error budgets conditional on the measured input tensor and attitude. They impose no game limits.

## Storage and indication

The axial impulses, headroom and resulting charges are binary fractions. For the clipped first step the trial value is 48.11328125. Its square and square root are exact. Rounding the quotient 48/48.11328125 and multiplying back rounds to exactly 48. The checker requires exact values. For the repeated three-axis input the stick length is exactly 1.5, so the checker rounds 1/3 to binary32 and uses its exact doubles for the components of magnitude 2/3. Products by 14.5, power-of-two times and the short sums here still fit in 53 bits.

For the oblique projection, the trial vector and sum of its squares are exact dyadics. The square root, division and multiplication give three rounding factors per output component. Squaring gives γ(6) times the squared capacity as the absolute radius-squared budget. In the cross product with the trial vector the quotient is common. Only the final component products disturb collinearity, bounded by γ(2) times the two 1-norms. The positive x direction excludes the antipode.

## Spin

For axial motion every rotation leaves x fixed, including the unknown midpoint. Let S be the sum of the magnitudes of the initial total spin L₀, both rotor readings and J, using the common tensor. Then |Īω₀| ≤ S. Forming Ī and multiplying by ω₀ cost two roundings. The three successive sums add h₀ and J and subtract h₁. The exact partial sums after each operation have magnitude at most S. The accumulated absolute error at this point is bounded by γ(5) S. For a positive diagonal tensor the inverse by cofactors costs at most four factors, one numerator product, two determinant products and a division. The final product and conversion from the rounded mean back to Ī add two more. Bounding both halves by six factors gives γ(12) S.

For general free rotation, let r(q) bound the 2-norm error of [Frame.rotate](../../core/rigid/frame.gd) against the normalized rotation. Write q = (v,w), a = max |vᵢ|. Using q as stored introduces at most 2 |‖q‖² − 1| since the unnormalized operation is Id + ‖q‖²(R − Id). The two cross products have at most five rounded operations on any path. Scaling by two is exact. In each component the absolute coefficient sum is bounded by 1 + 4|w|a + 8a². Since √3 < 7/4, take

```text
r(q) = 2 |‖q‖² − 1| + (7/4) γ(5) (1 + 4|w|a + 8a²)
```

The checker also requires |‖q‖² − 1| ≤ γ(10). Normalization uses a sum of four squares with four roundings on its longest path. The square root, reciprocal and final scaling contribute twice each to the squared norm. This bound concerns normalization alone.

Charge two factors for Iω₀ + h₀, r at each endpoint, then six factors for subtracting h₁, the inverse and final product. Multiply their combined relative bound by the sum of the 1-norms of Iω₀, h₀ and h₁. This uses the unit operator norm of an exact rotation. It does not require accuracy of the intermediate attitude prediction.

## Release

Consider the [inertia reduction](../../core/rigid/inertia.gd) on the y stack at 0, −1 and −2 m. Treat the installed binary64 masses and part moments as inputs. The nominal mass centre c has relative error bounded by γ(5). The first mass moment has only one nontrivial addition, total mass at most two, followed by a reciprocal and a product. For an arm d = y − c, use e = γ(6)(|y| + |c|). The same bound applies to the difference between a piece centre and the original centre. The initial y coordinate is zero and the attitude is identity.

An arm error bounded by e changes its parallel-axis term by at most m e (2|d| + e). Sum these terms and let B = Σ m (|d| + e)². For the transverse moments the remaining path is one square, one addition, a mass product and up to two reductions. For the longitudinal moment the squared arm cancels, but adding it to the part moment and subtracting it can round. Counting the rounded square as a common input, the absolute terms are at most the exact moment plus 2(1 + u)B. With measured moment A, the residual rounding allowance is therefore

```text
γ(5) (|A| + 2(1 + u)B) / (1 − γ(5)).
```

For orbital momentum, the transverse velocities are checked exactly against ω × d. The axial kick has just a reciprocal and a product, and contributes no moment. Include the arm error above and the actual piece mass error times the measured squared offset. Sum the original, piece and orbital moment budgets and multiply by the largest absolute rate component. The resulting allowance is in N m s. Different joint geometry, off-diagonal tensors, other propulsion histories and arbitrary step sizes would need their own analysis.
