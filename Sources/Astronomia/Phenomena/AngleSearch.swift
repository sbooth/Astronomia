//
// SPDX-FileCopyrightText: 2026 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

/// A search of an interval for the instants when an angle that increases steadily, as the Sun's
/// longitude or the excess of the Moon's longitude over the Sun's, reaches any of some target
/// angles, as the multiples of 90°.
///
/// From each sample the next target is predicted from the angle's mean motion and bracketed by
/// a margin either side, which the angle's true motion keeps it within, and the instant it is
/// reached is found to 0.1 s by ``RootFinder``; a target more than a quarter turn ahead is
/// first approached. The search then continues a day later, or
/// halfway to the next target if that is nearer. It assumes nothing of the span over which the
/// angle can be evaluated: where it can't be at the end of a bracket, as past the end of an
/// ephemeris's coverage, the bracket closes nearer the event.
struct AngleSearch<Failure: Error> {
	/// The angle at a time.
	struct Sample {
		/// The time, in days after the start of the interval.
		let time: Double
		/// The instant of the time.
		let instant: Instant<TT>
		/// The angle, in radians in the right-open interval [0, 2π).
		let angle: Double
	}

	/// The precision of an event, 0.1 s, in days.
	static var tolerance: Double { 0.1 / secondsPerDay }
	/// The most evaluations to refine one event.
	static var maximumIterations: Int { 100 }

	/// The multiples of 90°, in radians.
	static var quarters: [Double] { [0, halfPi, .pi, 3 * halfPi] }

	/// The length of the interval, in days.
	let length: Double
	/// The target angles, in radians, in increasing order in the right-open interval [0, 2π),
	/// without repeats.
	let targets: [Double]
	/// The angle's mean motion, in radians per day.
	let meanMotion: Double
	/// The half-width of the bracket around a predicted event, in days.
	let margin: Double
	/// Returns the angle at a time, in days after the start of the interval.
	let evaluate: (Double) throws(Failure) -> Sample

	/// Creates a search.
	///
	/// - Parameters:
	///   - length: The length of the interval, in days.
	///   - targets: The target angles, in radians, in increasing order in the right-open
	///     interval [0, 2π), without repeats, by default the multiples of 90°.
	///   - meanMotion: The angle's mean motion, in radians per day.
	///   - margin: The half-width of the bracket around a predicted event, in days.
	///   - evaluate: Returns the angle at a time, in days after the start of the interval.
	init(length: Double, targets: [Double] = quarters, meanMotion: Double, margin: Double, evaluate: @escaping (Double) throws(Failure) -> Sample) {
		self.length = length
		self.targets = targets
		self.meanMotion = meanMotion
		self.margin = margin
		self.evaluate = evaluate
	}

	/// Returns the targets reached in the interval, in order: the index of the target, and the
	/// instant.
	///
	/// - Parameters:
	///   - only: The index of the only target to find, or `nil` for every target. Other targets
	///     are bracketed, to step past them, but not refined or returned; they must be farther
	///     apart than twice the margin, as the multiples of 90° are, so that a bracket passes
	///     no more than one.
	///   - stoppingAfterFirst: Whether to stop at the first target found, without evaluating
	///     the angle for the rest of the interval.
	func events(only: Int? = nil, stoppingAfterFirst: Bool = false) throws(Failure) -> [(index: Int, instant: Instant<TT>)] {
		var events: [(index: Int, instant: Instant<TT>)] = []
		guard !targets.isEmpty else { return events }
		var current = try evaluate(0)
		while current.time < length {
			// The next target after the current angle, on the next turn past the last, and
			// when the angle reaches it
			let next = targets.firstIndex { $0 > current.angle } ?? targets.count
			let index = next % targets.count
			let target = next < targets.count ? targets[next] : targets[0] + twoPi
			// How far the angle is past the target is told only within half a turn of it, so
			// a target more than a quarter turn ahead, as when the targets are few, is first
			// approached to within an eighth of a turn.
			if target - current.angle > halfPi {
				let approach = current.time + (target - current.angle - halfPi / 2) / meanMotion
				guard approach < length else { break }
				current = try evaluate(approach)
				continue
			}
			let predicted = current.time + (target - current.angle) / meanMotion
			/// How far past the target the angle is, negative before it.
			let past = { (sample: Sample) in Self.reduced(sample.angle - target) }

			// The bracket is the margin either side of the prediction, within the interval and
			// after the current time, which is before the event.
			var lower = current
			var upper: Sample? = nil
			if predicted - margin > current.time, predicted - margin < length {
				let sample = try evaluate(predicted - margin)
				if past(sample) < 0 {
					lower = sample
				} else {
					upper = sample
				}
			}
			if upper == nil {
				let sample = try sampleAfter(lower, past: past, at: min(predicted + margin, length))
				guard past(sample) >= 0 else {
					// The event is after the end of the interval, or past the bracket, which the
					// angle's motion doesn't allow but a custom ephemeris might.
					if sample.time >= length { break }
					current = sample
					continue
				}
				upper = sample
			}
			guard let upper else { break }
			if let only, index != only {
				// Step past another target without refining it.
				current = upper
				continue
			}
			let event = try RootFinder.refine(lower, upper, time: \.time, tolerance: Self.tolerance, maximumIterations: Self.maximumIterations, evaluate: evaluate, function: past)
			events.append((index, event.instant))
			if stoppingAfterFirst {
				break
			}
			// The search continues a day later, or halfway to the next target if it is
			// nearer, which is still before it.
			let following = index + 1 < targets.count ? targets[index + 1] : targets[0] + twoPi
			let resume = event.time + min(1, (following - targets[index]) / meanMotion / 2)
			guard resume < length else { break }
			current = try evaluate(resume)
		}
		return events
	}

	/// Returns the sample closing a bracket after a sample before the target, or the sample at
	/// the time if the angle is before the target there.
	///
	/// Where the angle can't be evaluated at the time, as past the end of an ephemeris's
	/// coverage, the time moves back halfway to the latest time that is before the target,
	/// until the angle can be evaluated past the target, so that an event near the end of the
	/// coverage is bracketed without assuming where the coverage ends.
	///
	/// - Parameters:
	///   - lower: A sample before the target.
	///   - past: How far past the target the angle of a sample is, negative before it.
	///   - time: The time to close the bracket.
	/// - Returns: A sample past the target, or one at `time` before it.
	/// - Throws: The failure to evaluate the angle when the times that fail come within the
	///   tolerance of a time that is before the target.
	func sampleAfter(_ lower: Sample, past: (Sample) -> Double, at time: Double) throws(Failure) -> Sample {
		var lower = lower
		var time = time
		// The earliest time the angle couldn't be evaluated, and the error
		var failed: (time: Double, error: Failure)? = nil
		while true {
			do throws(Failure) {
				let sample = try evaluate(time)
				guard failed != nil, past(sample) < 0 else {
					return sample
				}
				// The target is between this sample and a time that failed.
				lower = sample
			} catch {
				failed = (time, error)
			}
			// Halfway to the time that failed, until there is no time between them to tell
			if let failed {
				time = (lower.time + failed.time) / 2
				guard failed.time - lower.time > Self.tolerance, time > lower.time else {
					throw failed.error
				}
			}
		}
	}

	/// Returns an angle reduced to the left-open interval (-π, π].
	static func reduced(_ angle: Double) -> Double {
		let r = angle.remainder(dividingBy: twoPi)
		return r == -.pi ? .pi : r
	}
}

/// An interval of TT, with the instants of times within it.
struct SearchInterval {
	/// An error converting or checking an interval.
	enum Failure: Error {
		/// The interval ends before it starts.
		case invalidInterval
		/// The interval can't be converted to TT.
		case timescaleConversion(TimescaleConversionError)
	}

	/// The start of the interval.
	let start: Instant<TT>
	/// The end of the interval.
	let end: Instant<TT>
	/// The length of the interval, in days.
	let length: Double

	/// Creates an interval from instants in a timescale.
	///
	/// - Throws: A ``Failure`` if the instants can't be converted to TT, or the interval ends
	///   before it starts.
	init<Scale: Timescale>(from start: Instant<Scale>, to end: Instant<Scale>, context: Scale.Context) throws(Failure) {
		do throws(TimescaleConversionError) {
			self.start = try start.converted(to: TT.self, sourceContext: context)
			self.end = try end.converted(to: TT.self, sourceContext: context)
		} catch {
			throw .timescaleConversion(error)
		}
		guard self.start <= self.end else {
			throw .invalidInterval
		}
		length = self.end.julianDate.daysSinceJ2000 - self.start.julianDate.daysSinceJ2000
	}

	/// Returns the instant some days after the start, at most the end.
	///
	/// - Throws: ``Failure/invalidInterval`` if the instant can't be represented, which a time
	///   between two representable instants never is.
	func instant(_ days: Double) throws(Failure) -> Instant<TT> {
		if days >= length {
			return end
		}
		do throws(JulianDateError) {
			return Instant(try start.julianDate.adding(days: days))
		} catch {
			throw .invalidInterval
		}
	}
}
