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
/// first approached. The search then continues a day later, or halfway to the next target if
/// that is nearer, taking the targets in turn. It assumes nothing of the span over which the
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
	/// The targets are taken in turn, each once: after a target, the next is the one after it,
	/// on the next turn after the last. Angles are compared on a scale that doesn't wrap, each
	/// sample's angle unwrapped from the last by the mean motion between them, so a target
	/// passed within the tolerance of the one before it, as when targets are nearer than the
	/// angle's motion in 0.1 s, is bracketed between a sample before it and the sample after it,
	/// not taken for one ahead.
	///
	/// - Parameters:
	///   - only: The index of the only target to find, or `nil` for every target. Other targets
	///     are bracketed, to step past them, but not refined or returned.
	///   - stoppingAfterFirst: Whether to stop at the first target found, without evaluating
	///     the angle for the rest of the interval.
	func events(only: Int? = nil, stoppingAfterFirst: Bool = false) throws(Failure) -> [(index: Int, instant: Instant<TT>)] {
		var events: [(index: Int, instant: Instant<TT>)] = []
		guard !targets.isEmpty else { return events }
		let count = targets.count
		var current = try evaluate(0)
		// The scale that doesn't wrap starts at the first sample's angle, and each sample is
		// unwrapped from the current one.
		var currentUnwrapped = current.angle
		/// Returns a sample's angle on the scale that doesn't wrap, from the current sample's
		/// by the mean motion between them.
		func unwrapped(_ sample: Sample) -> Double {
			let motion = meanMotion * (sample.time - current.time)
			return currentUnwrapped + motion + Self.reduced(sample.angle - current.angle - motion)
		}
		// The next target, counted from the first target of the first sample's turn: its index
		// is `next % count`, on turn `next / count`.
		var next = targets.firstIndex { $0 > current.angle } ?? count
		// A sample before the next target
		var before = current

		/// Moves the current sample on, keeping it on the scale.
		func advance(to sample: Sample) {
			currentUnwrapped = unwrapped(sample)
			current = sample
		}

		// A target passed by the last sample, even one at the end of the interval, is found
		// before the search ends.
		while true {
			let index = next % count
			let target = targets[index] + twoPi * Double(next / count)
			// The target on the raw angles, within a turn after the current angle
			let rawTarget = targets[index] > current.angle ? targets[index] : targets[index] + twoPi
			/// How far past the target the angle is, negative before it.
			let past = { (sample: Sample) in Self.reduced(sample.angle - rawTarget) }

			let lower: Sample
			let upper: Sample
			if currentUnwrapped >= target {
				// The angle passed the target between a sample before it and the current sample,
				// as when it is within the tolerance of the target before it.
				lower = before
				upper = current
			} else {
				guard current.time < length else { break }
				// How far ahead the target is, from the raw angles unless they are a turn out
				var ahead = rawTarget - current.angle
				if abs(ahead - (target - currentUnwrapped)) > .pi {
					ahead = target - currentUnwrapped
				}
				// The angle's distance past the target is told only within half a turn of it, so a
				// target more than a quarter turn ahead, as when the targets are few, is first
				// approached to within an eighth of a turn, by steps of at most a quarter turn of
				// the mean motion: an angle slower than its mean motion, as of a custom
				// ephemeris, is then unwrapped within half a turn of the step, not onto the next
				// turn past a target it never reaches.
				if ahead > halfPi {
					let approach = current.time + min(ahead - halfPi / 2, halfPi) / meanMotion
					guard approach < length else { break }
					advance(to: try evaluate(approach))
					if currentUnwrapped < target {
						before = current
					}
					continue
				}
				let predicted = current.time + ahead / meanMotion

				// The bracket is the margin either side of the prediction, within the interval
				// and after the current time, which is before the event.
				var bracketLower = current
				var bracketUpper: Sample? = nil
				if predicted - margin > current.time, predicted - margin < length {
					let sample = try evaluate(predicted - margin)
					if past(sample) < 0 {
						bracketLower = sample
					} else {
						bracketUpper = sample
					}
				}
				if bracketUpper == nil {
					let sample = try sampleAfter(bracketLower, past: past, at: min(predicted + margin, length))
					guard past(sample) >= 0 else {
						// The event is after the end of the interval, or past the bracket, which
						// the angle's motion doesn't allow but a custom ephemeris might.
						if sample.time >= length { break }
						advance(to: sample)
						before = current
						continue
					}
					bracketUpper = sample
				}
				guard let bracketUpper else { break }
				lower = bracketLower
				upper = bracketUpper
			}

			var event: Sample? = nil
			if only == nil || index == only {
				let found = try RootFinder.refine(lower, upper, time: \.time, tolerance: Self.tolerance, maximumIterations: Self.maximumIterations, evaluate: evaluate, function: past)
				events.append((index, found.instant))
				if stoppingAfterFirst {
					break
				}
				event = found
			}

			// The next target, and a sample before it: the event if it is, or else the lower end
			// of the bracket, which is before this target
			next += 1
			let following = targets[next % count] + twoPi * Double(next / count)
			if let event, unwrapped(event) < following {
				before = event
			} else {
				before = lower
			}
			if let event {
				// The search continues a day later, or halfway to the next target if it is
				// nearer; if that is past it, the target is bracketed from the sample before it.
				// Past the end of the interval, it continues from the end of the bracket, the
				// latest sample, so that targets it passed are found.
				let resume = event.time + min(1, (following - target) / meanMotion / 2)
				if resume < length {
					advance(to: try evaluate(resume))
				} else {
					advance(to: upper)
				}
			} else {
				// Step past another target without refining it.
				advance(to: upper)
			}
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
