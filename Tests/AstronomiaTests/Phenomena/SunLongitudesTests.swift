//
// SPDX-FileCopyrightText: 2027 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

import Testing
@testable import Astronomia

@Suite struct SunLongitudesTests {
	/// DE421 from October 15 to November 15, 2025, when the Sun's longitude is about 202° to
	/// 233°
	static let excerpt = try! JPLEphemeris(contentsOf: SPKKernelTests.excerptPath)

	static func instant(_ julianDate: Double) throws -> Instant<TT> {
		Instant<TT>(try JulianDate(julianDate: julianDate))
	}

	static func julianDate(_ instant: Instant<TT>) -> Double {
		instant.julianDate.daysSinceJ2000 + 2_451_545
	}

	/// Expects the Sun's apparent longitude at an event to be the event's, within its motion
	/// over 0.1 s, about 0.004".
	static func expectSunIsAtTheLongitude<E: GeocentricEphemeris>(_ event: Sun.LongitudeEvent, ephemeris: E) throws {
		let longitude = try Seasons.apparentLongitude(at: event.instant, earthOrientation: .model, ephemeris: ephemeris)
		let difference = (longitude - event.longitude.radians).remainder(dividingBy: twoPi)
		#expect(abs(difference) <= Angle(arcseconds: 0.01).radians, "\(event.longitude.degrees)°")
	}

	@Test func theQuartersAreTheSeasons() throws {
		// The equinoxes and solstices, found from targets that may differ from theirs in the
		// last bit, within the 0.1 s of each search
		let start = try Self.instant(2_460_676.5)
		let end = try Self.instant(2_461_406.5)
		let quarters = try Sun.longitudeEvents([.degrees(0), .degrees(90), .degrees(180), .degrees(270)], from: start, to: end, ephemeris: CircularEphemeris())
		let seasons = try Seasons.events(from: start, to: end, ephemeris: CircularEphemeris())
		#expect(quarters.count == 7 && seasons.count == 7)
		#expect(zip(quarters, seasons).allSatisfy { abs(Self.julianDate($0.instant) - Self.julianDate($1.instant)) * secondsPerDay <= 0.2 })
		#expect(zip(quarters, seasons).allSatisfy { abs($0.longitude.radians - $1.kind.longitude.radians) <= 1e-15 })
	}

	@Test func solarTerms() throws {
		// A year of the 24 solar terms, each 14 to 17 days after the last on the circular
		// orbit in the plane of the equator, at its longitude
		let start = try Self.instant(2_461_041.5)
		let end = try Self.instant(2_461_407.5)
		let longitudes = stride(from: 0, to: 360, by: 15).map { Angle.degrees(Double($0)) }
		let events = try Sun.longitudeEvents(longitudes, from: start, to: end, ephemeris: CircularEphemeris())
		#expect(events.count == 24)
		let days = zip(events, events.dropFirst()).map { Self.julianDate($1.instant) - Self.julianDate($0.instant) }
		#expect(days.allSatisfy { $0 > 14 && $0 < 17 }, "\(days)")
		let steps = zip(events, events.dropFirst()).map { ($1.longitude.degrees - $0.longitude.degrees + 360).truncatingRemainder(dividingBy: 360) }
		#expect(steps.allSatisfy { abs($0 - 15) < 1e-9 })
		for event in events {
			try Self.expectSunIsAtTheLongitude(event, ephemeris: CircularEphemeris())
		}
	}

	@Test func nearbyLongitudes() throws {
		// From DE421, longitudes a degree apart, nearer than the margin of a prediction, are
		// each found, about a day apart, and one between two is found between them; 225° is
		// the cross-quarter day of November 7, 2025.
		let start = try Self.instant(2_460_965.5)
		let end = try Self.instant(2_460_992.5)
		let degrees = Array(stride(from: 210.0, through: 230, by: 1)) + [225.5]
		let events = try Sun.longitudeEvents(degrees.map { .degrees($0) }, from: start, to: end, ephemeris: Self.excerpt)
		let found = events.map { $0.longitude.radians }
		#expect(found == degrees.sorted().map { Angle.degrees($0).radians })
		let instants = events.map { $0.instant }
		#expect(instants == instants.sorted())
		for event in events {
			try Self.expectSunIsAtTheLongitude(event, ephemeris: Self.excerpt)
		}
		let crossQuarter = try #require(events.first { $0.longitude == .degrees(225) })
		#expect(crossQuarter.instant.julianDate.calendarDate.day == 7)
	}

	@Test func longitudesAreReduced() throws {
		let start = try Self.instant(2_461_041.5)
		let end = try Self.instant(2_461_406.5)
		// 360° and -360° are 0°, and -15° is 345°, each found once.
		let events = try Sun.longitudeEvents([.degrees(360), .degrees(0), .degrees(-360), .degrees(-15)], from: start, to: end, ephemeris: CircularEphemeris())
		let longitudes = events.map { $0.longitude.degrees }.sorted()
		#expect(longitudes.count == 2)
		#expect(longitudes.first == 0)
		#expect(abs((longitudes.last ?? 0) - 345) < 1e-12)
		#expect(try Sun.longitudeEvents([], from: start, to: end).isEmpty)
		#expect(try Sun.reducedLongitudes([.degrees(-1e-300)]) == [0])
	}

	@Test func nextLongitudeEvents() throws {
		let start = try Self.instant(2_461_041.5)
		let events = try Sun.longitudeEvents([.degrees(45)], from: start, to: Self.instant(2_461_406.5), ephemeris: CircularEphemeris())
		let next = try Sun.nextLongitudeEvent(.degrees(45), after: start, ephemeris: CircularEphemeris())
		#expect(events.count == 1 && next == events[0])
		// From the event itself, the next is a tropical year later.
		let following = try Sun.nextLongitudeEvent(.degrees(45), after: next.instant, ephemeris: CircularEphemeris())
		let days = Self.julianDate(following.instant) - Self.julianDate(next.instant)
		#expect(abs(days - 365.242) < 0.01)
		// From DE421
		let crossQuarter = try Sun.nextLongitudeEvent(.degrees(225), after: Self.instant(2_460_965.5), ephemeris: Self.excerpt)
		try Self.expectSunIsAtTheLongitude(crossQuarter, ephemeris: Self.excerpt)
	}

	@Test func errors() throws {
		let start = try Self.instant(2_461_041.5)
		#expect(throws: Sun.LongitudeError.invalidLongitude) { try Sun.longitudeEvents([.degrees(.nan)], from: start, to: start) }
		#expect(throws: Sun.LongitudeError.invalidLongitude) { try Sun.nextLongitudeEvent(.degrees(.infinity), after: start) }
		#expect(throws: Sun.LongitudeError.invalidInterval) { try Sun.longitudeEvents([.degrees(45)], from: start, to: Self.instant(2_461_040.5)) }
		// An Earth on an orbit ten times as long doesn't bring the Sun a turn round in a year,
		// and a longitude 10° behind it isn't reached.
		let slow = CircularEphemeris(period: 3_652.563_63)
		let longitude = try Seasons.apparentLongitude(at: start, earthOrientation: .model, ephemeris: slow)
		#expect(throws: Sun.LongitudeError.longitudeNotFound) { try Sun.nextLongitudeEvent(.radians(longitude - Angle.degrees(10).radians), after: start, ephemeris: slow) }
		// Past the ephemeris's coverage, which ends before the Sun reaches 270°
		#expect(throws: Sun.LongitudeError.ephemeris(.outsideCoverage)) { try Sun.nextLongitudeEvent(.degrees(270), after: Self.instant(2_460_965.5), ephemeris: Self.excerpt) }
	}
}
