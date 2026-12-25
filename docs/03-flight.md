# 03 · Physics, propulsion and atmospheric flight

**Flight contract.** The simulation owns position, velocity, attitude, angular momentum, resources and damage. Controls request forces or actions. Visual effects observe the result. A dropped render frame must never give a ship extra thrust.

## SIM-01 · State and time

Use SI units internally. Each pose has a frame ID and an epoch. Store inertial translation and velocity as double-precision components. Use right-handed axes, +Z along the reference body's north pole and +X toward the epoch meridian in its equatorial plane. +Y completes the basis. Vehicle +X points forward, +Y left and +Z up. Normalize attitude quaternions after integration. The Godot adapter maps simulation (x, y, z) to (−y, z, −x), preserving handedness and putting forward along −Z.

Use integer ticks at a proposed 120 Hz for active vehicles. Sample held axes at tick boundaries and latch short presses exactly once. Allow bounded contact substeps. Interpolate the latest two completed poses for rendering. When overloaded, slow active game time and expose the slowdown. Never discard an authoritative step. Pause allows inspection, planning and saving with zero resource consumption.

At each tick, apply queued commands in stable order, update topology, solve power and fuel demand, evaluate forces, integrate, resolve contacts, update heat and damage, commit changes, then publish a read-only snapshot. An event inside a step splits that interval. Schedule dependent effects once at the split. Order unrelated events by stable entity and command IDs.

## SIM-02 · Propulsion and control

For a thrust axis at a mount, add force in the rotated direction and torque from the lever arm crossed with force. For specific impulse in seconds, mass flow equals thrust divided by specific impulse times standard gravity in the denominator, using 9.80665 m/s². Interpolate paired thrust and impulse curves at ambient pressure, clamp outside the data range and flag invalid content before flight.

Reserve all mixture components in the specified proportions. When one runs out partway through a tick, shorten the burn and integrate the remaining interval unpowered. Never consume the full quantity of a nonlimiting component. Equal-priority consumers share shortages in proportion to demand. Drain equal-priority tanks in proportion to accessible content. Publish actual impulse and consumption for the editor and replay.

Pilot inputs cover pitch, yaw, roll, three translation axes, throttle, trim, brakes, hold, cutoff, stage and abort. Rate damping tracks a requested angular velocity. Attitude hold tracks a quaternion error along its shorter arc, limits commanded torque and stops integral windup when saturated. Allocate control to available gimbals, aerodynamic surfaces, reaction wheels and thrusters. Expose limited torque, depleted propellant and wheel saturation separately. Manual override disengages the conflicting axis immediately.

## SIM-03 · Atmosphere and recovery

Compute air-relative velocity by subtracting body rotation and local wind from inertial velocity. Sample a shared density, temperature, pressure and sound-speed profile by height. Interpolate smoothly to vacuum. Dynamic pressure is half the density times airspeed squared. Drag opposes air-relative motion. Lift is perpendicular to it. Use annotated coefficient curves by Mach number, angle of attack and deployed state. Apply forces at physical centres. Skip normalization at negligible speed.

Approximate shielding with exposed area samples, cached by stable geometry and invalidated by separation, bay motion or breakage. A closed fairing protects only enclosed parts. Model stall by a smooth fall in lift after peak angle. Show the separation of airspeed, ground speed and orbital speed, especially on rotating worlds. An aircraft should be able to taxi, rotate, glide after power loss, flare and stop on brakes.

Track internal energy by part. Convective entry heating scales with the square root of density divided by nose radius, multiplied by speed cubed, with a calibrated coefficient. Conduct between linked parts using equal and opposite heat transfers. Radiate from exposed area using absolute temperature to the fourth power relative to the background. Ablation consumes shielding and releases mass. Substep or solve implicitly for stiff thermal links. Show remaining protection and earliest predicted limit with uncertainty.

A canopy can arm, partially inflate, fully inflate, tear or be cut. Gate each transition on its pressure, speed, altitude and temperature envelope. Ramp drag during deployment. A hard landing first compresses the suspension, then transfers remaining impulse into the structure. Use sampled submerged volumes for buoyancy and relative flow for water drag. Flotation bags alter displaced volume and can right a capsule. A recovered vehicle retains damage and inventory until inspected.

## SIM-04 · Failure and recovery

Start with rigid assemblies and instrumented structural links. Estimate link loads from component inertial and external forces, use a constrained solve for loops and reserve flexible joints for an explicit subset. Do not select arbitrary breakage from render-frame jitter. Require a defined impulse threshold or accumulated overload time. Record initiating part, load, threshold and resulting disconnected systems.

**Reference tests.** A constant 9,806.65 N engine at 250 s consumes 4 kg/s. With 1 kg accessible it burns for 0.25 s and delivers 2,451.6625 N s. A 100 m/s flow at 1.2 kg/m³ yields 6,000 Pa. A drag area of 2 m² at coefficient 0.5 yields 6,000 N. A body rotating with still air sees zero aerodynamic force. Two insulated linked tanks exchange heat with no net energy gain.

Run these cases at 30, 60 and 144 rendered frames per second with identical timestamped inputs. Compare simulation ticks, terminal state and fault chronology. Repeat with empty tanks, inverted components, zero airspeed, a terrain seam and an intentionally late frame. Archive the first divergent tick.
