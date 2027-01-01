//
// SPDX-FileCopyrightText: 2027 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

import Testing
@testable import Astronomia

@Suite struct AngleSearchTests {
	/// The rate of the angle, a turn in 365 days, in radians per day.
	static let rate = twoPi / 365
	/// The angle at the start, in radians.
	static let start = 0.3

	/// A search of an angle that increases at a constant rate from ``start``, by default its
	/// mean motion, with each sample's instant its time after J2000.0.
	static func search(_ targets: [Double], length: Double, rate actual: Double = rate) -> AngleSearch<Never> {
		AngleSearch<Never>(length: length, targets: targets, meanMotion: rate, margin: 5) { (days: Double) -> AngleSearch<Never>.Sample in
			let angle = (start + actual * days).truncatingRemainder(dividingBy: twoPi)
			return .init(time: days, instant: Instant<TT>(try! JulianDate.j2000.adding(days: days)), angle: angle)
		}
	}

	/// The times a constant rate reaches targets in an interval, in order, by index.
	static func crossings(_ targets: [Double], length: Double, rate: Double = rate) -> [(index: Int, time: Double)] {
		var crossings: [(index: Int, time: Double)] = []
		for (index, target) in targets.enumerated() {
			var angle = target > start ? target : target + twoPi
			while (angle - start) / rate <= length {
				crossings.append((index, (angle - start) / rate))
				angle += twoPi
			}
		}
		return crossings.sorted { $0.time < $1.time }
	}

	/// Expects a search to find each crossing once, in order, within its tolerance.
	static func expectCrossings(_ targets: [Double], length: Double, rate: Double = rate, only: Int? = nil, sourceLocation: SourceLocation = #_sourceLocation) {
		let events = search(targets, length: length, rate: rate).events(only: only)
		let expected = crossings(targets, length: length, rate: rate).filter { only == nil || $0.index == only }
		#expect(events.map { $0.index } == expected.map { $0.index }, sourceLocation: sourceLocation)
		for (event, crossing) in zip(events, expected) {
			let time = event.instant.julianDate.daysSinceJ2000
			#expect(abs(time - crossing.time) * secondsPerDay <= 0.11, "\(crossing)", sourceLocation: sourceLocation)
		}
	}

	@Test func targetsNearerThanTheTolerance() {
		// Targets apart by under the angle's motion in a millisecond, each found once, and one
		// far from them
		Self.expectCrossings([1, 1 + 1e-10, 1 + 2e-10, 3], length: 800)
		// Only one of them
		Self.expectCrossings([1, 1 + 1e-10, 1 + 2e-10, 3], length: 800, only: 1)
	}

	@Test func manyNearbyTargets() {
		// Targets 20 minutes of motion apart, nearer than the margin of a prediction, from day
		// 40.7 to 43.4
		let targets = (0 ..< 200).map { 1 + Double($0) * Self.rate / 72 }
		#expect(Self.crossings(targets, length: 50).count == 200)
		Self.expectCrossings(targets, length: 50)
	}

	@Test func targetsPassedAtTheEnd() {
		// In an interval of 43.2 ms, shorter than the tolerance, crossings at 25.92 ms and
		// 34.56 ms: the refinement of the first ends at the end of the interval, past both.
		let length = 0.0432 / secondsPerDay
		let targets = [25.92, 34.56].map { Self.start + Self.rate * $0 / 1_000 / secondsPerDay }
		#expect(Self.crossings(targets, length: length).count == 2)
		Self.expectCrossings(targets, length: length)
		// Stepping past the first without refining it
		Self.expectCrossings(targets, length: length, only: 1)
	}

	@Test func anAngleSlowerThanItsMeanMotion() {
		// An angle at a tenth of its mean motion never reaches a target nearly a turn ahead, and
		// reaches one a little ahead after 348 days.
		Self.expectCrossings([Self.start - 0.1], length: 400, rate: Self.rate / 10)
		#expect(Self.search([Self.start - 0.1], length: 400, rate: Self.rate / 10).events().isEmpty)
		Self.expectCrossings([Self.start + 0.6], length: 400, rate: Self.rate / 10)
	}

	@Test func oneTargetOverTurns() {
		// One target, a turn ahead after each event, and one just behind the start
		Self.expectCrossings([0.5], length: 1_200)
		Self.expectCrossings([Self.start - 1e-9], length: 1_200)
	}

	@Test func theQuartersAsBefore() {
		Self.expectCrossings(AngleSearch<Never>.quarters, length: 1_000)
		Self.expectCrossings(AngleSearch<Never>.quarters, length: 1_000, only: 2)
	}
}
