import StuntCore

func degrees(_ value: Double) -> Double {
    value * .pi / 180
}

func sample(
    time: Double,
    position: Vec3 = .zero,
    velocity: Vec3 = .zero,
    orientation: Quat = .identity,
    grounded: Bool
) -> VehicleSample {
    VehicleSample(
        time: time,
        position: position,
        velocity: velocity,
        orientation: orientation,
        isGrounded: grounded
    )
}

/// Grounded rest, takeoff at t=0, then `steps` local rotations spread across `airtime`, landing on the last step.
func rotationFlight(
    axis: Vec3,
    radians: Double,
    airtime: Double,
    steps: Int,
    groundedAtEnd: Bool = true
) -> [VehicleSample] {
    var samples = [
        sample(time: 0, grounded: true),
        sample(time: 0, grounded: false),
    ]
    var orientation = Quat.identity
    let step = radians / Double(steps)
    for index in 1...steps {
        orientation = orientation * Quat.axisAngle(axis: axis, radians: step)
        let time = airtime * Double(index) / Double(steps)
        let isLast = index == steps
        samples.append(sample(
            time: time,
            orientation: orientation,
            grounded: groundedAtEnd && isLast
        ))
    }
    return samples
}

@discardableResult
func play(
    _ samples: [VehicleSample],
    input: DriveInput = .idle,
    session: inout GameSession
) -> [TickOutcome] {
    var previousTime = samples.first?.time ?? 0
    return samples.map { sample in
        let dt = sample.time - previousTime
        previousTime = sample.time
        return session.advance(sample: sample, input: input, deltaTime: dt)
    }
}
