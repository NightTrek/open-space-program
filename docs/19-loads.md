# Follow the forces through a vehicle

## Trace the stack

Keep **Spire** in the **Vertical bay**. Click the bar chart below the parts tray (**Flight estimates**), then choose **Load paths**. Select **#7 Towline** from the list or click the bell on the model. Five joints connect the engine to the capsule. Use **Next** above the connections to reach the last one. Each row gives the loaded mass on the child side of that connection.

Try **Explode**. The parts move apart on screen while the stored design and its mass distribution stay fixed. Click **Assemble** to see the mass centre and the scale again. Drag to rotate, right-drag to pan and scroll to zoom. Try the same view in the aircraft bay. Follow a wing fitting back to Swift’s centrebody.

## Read the forces

Choose **‹ Assembly** to return. If you tried Swift, switch back to **Spire** in the **Vertical bay**. Choose **Roll out**.

1. In compact flight, click **Panel F3** or press **F3** to reveal **Sensors**. Open **Sensors** and select **#7 Towline** under **Heat and loads**. Choose **Load paths → Record loads**. The button changes to **Stop recording** and the clock stays paused.
2. Choose **Full**, then **Stage**, enter `2.375` seconds and press **Advance**. The engines take time to reach full thrust. Compare the measured thrust in the bottom bar with the reaction at the engine mount.
3. Select **#5 → #4** in the connection list. In this example the whole joint carries about 105.53 kN of compression. Select **Part share**. Towline contributes 418.47 kN at the same connection. The moving tank and the rest of the lower stage account for the difference.
4. Switch to **Applied forces** and choose **Aerodynamics**. Compare **Whole vehicle** with one part. In this vertical climb the air acts toward the tail. Compare the negative Y component with the positive Y force from the engines. Select **Joint reactions** to return.

![The Towline engine contribution to the load at the upper end of the booster](assets/load_engine.png)

The green marker follows the selected part. Amber circles follow the connections toward the root. The blue cross locates the mass centre. The amber arrow shows direction. It foreshortens as the force turns toward the camera. A dot points toward you and a cross points away. Use the numerical readout for magnitude.

![Aerodynamic forces and the signed components of their resultant during ascent](assets/load_air.png)

**Whole joint** reports the force from parent to child at the child face. A positive axial load stretches the connection. A negative load compresses it. Shear and bending are magnitudes. **Part share** gives the selected part’s contribution at the observed acceleration. To recover the total, add the signed vectors of all the supported parts before taking a magnitude.

## Inspect stage separation

Save the flight. After restoring, open the same sensor and select **Record loads** again. Advance `0.125` seconds to obtain a fresh observation. Choose **Cut**, then **Stage** to release the lower section. This fires the real staging command.

Select **Separation** to see the impulse through each remaining attachment. Pick the root to read the kick on the whole piece. Return to **Flight → Flights**, select the detached stage and open its load view. It records the other side of the same event. A release impulse is in newton-seconds. Estimating a peak force would require a model of how long the release lasts.

Recording continues on a monitored piece after you close the instrument. Stopping clears that piece’s reading. Saving preserves the flight. A reload starts with the transient channels off. During a coast the force balance can still include rotation. When there is no fresh physical step the display identifies the earlier sample or shows only the fitting geometry.

For the assumptions, equations and tests see [attachment loads](proposals/load-paths.md). The model treats each branch as rigid and estimates reactions. It does not predict material strength or the failure of a particular bolt.
