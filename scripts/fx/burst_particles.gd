class_name BurstParticles
extends CPUParticles2D
## A one-shot particle puff that frees itself.
##
## CPUParticles2D rather than GPUParticles2D: it behaves the same on the
## Compatibility renderer, on the web and when headless.


## Emits [param count] particles of [param burst_color] flying at up to
## [param speed] px/s, then frees this node.
func play(burst_color: Color, count: int = 10, speed: float = 160.0, size: float = 4.0) -> void:
	color = burst_color
	amount = maxi(1, count)
	initial_velocity_min = speed * 0.35
	initial_velocity_max = speed
	scale_amount_min = size * 0.5
	scale_amount_max = size
	emitting = true
	# A timer instead of the `finished` signal: it also fires when particles
	# are not being simulated (headless), so bursts can never pile up.
	get_tree().create_timer(lifetime + 0.1).timeout.connect(queue_free)
