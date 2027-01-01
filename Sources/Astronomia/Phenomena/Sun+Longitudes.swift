//
// SPDX-FileCopyrightText: 2027 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

extension Sun {
	/// Returns the instants the Sun reaches some ecliptic longitudes in an interval, in order.
	///
	/// The Sun's longitude is its apparent geocentric ecliptic longitude in the true ecliptic
	/// and equinox of date, as for ``Seasons``: its apparent place seen from the center of the
	/// Earth, with light time, aberration, and the gravitational deflection of light, converted
	/// to ``TrueEclipticOfDate``. The events at 0°, 90°, 180°, and 270° are the equinoxes and
	/// solstices. Each event is found to 0.1 s.
	///
	/// ```swift
	/// let crossQuarters = try Sun.longitudeEvents(
	/// 	[.degrees(45), .degrees(135), .degrees(225), .degrees(315)], from: start, to: end)
	/// let next = try Sun.nextLongitudeEvent(.degrees(45), after: instant)
	/// ```
	///
	/// The Sun's apparent longitude moves about 2.5" a minute, so an error of 1" in its place
	/// moves an event by about 24 s. The methods taking the built-in ephemeris default to its
	/// full precision, which places the Sun about a dozen times for each event, about 0.2 s in a
	/// release build, as for the equinoxes and solstices, which are within 0.1 s of Skyfield's
	/// from 1900 to 2049, and within 0.13 s at ``SeriesPrecision/tenthArcsecond``. Each event
	/// is predicted from the one before, so a search for many longitudes places the Sun about as
	/// many times for each as a search for one.
	///
	/// - Parameters:
	///   - longitudes: The longitudes, each reduced to the right-open interval [0, 360)°; one
	///     given more than once, as 0° and 360°, is found once.
	///   - start: The start of the interval.
	///   - end: The end of the interval.
	///   - context: Observational data for converting the interval to TT.
	///   - earthOrientation: Observed Earth orientation, whose celestial pole offsets and
	///     precision apply to the nutation.
	///   - ephemeris: The ephemeris of the Sun and the Earth.
	/// - Returns: The events, in order of their instants.
	/// - Throws:
	///   - ``Sun/LongitudeError/invalidLongitude`` if a longitude isn't finite.
	///   - ``Sun/LongitudeError/invalidInterval`` if `end` is before `start`.
	///   - ``Sun/LongitudeError/timescaleConversion(_:)`` if the interval can't be converted to
	///     TT.
	///   - ``Sun/LongitudeError/ephemeris(_:)`` if a place of the Sun in the interval fails, as
	///     for an ``Observation``, such as outside the ephemeris's coverage.
	public static func longitudeEvents<E: GeocentricEphemeris, Scale: Timescale>(_ longitudes: [Angle], from start: Instant<Scale>, to end: Instant<Scale>, context: Scale.Context = Scale.defaultContext, earthOrientation: EarthOrientation = .model, ephemeris: E) throws(LongitudeError) -> [LongitudeEvent] {
		try longitudeEvents(longitudes, from: start, to: end, context: context, earthOrientation: earthOrientation, ephemeris: ephemeris, stoppingAfterFirst: false)
	}

	/// Returns the instants the Sun reaches some ecliptic longitudes in an interval, in order,
	/// with the built-in ephemeris.
	///
	/// - Parameters:
	///   - longitudes: The longitudes, each reduced to the right-open interval [0, 360)°; one
	///     given more than once is found once.
	///   - start: The start of the interval.
	///   - end: The end of the interval.
	///   - context: Observational data for converting the interval to TT.
	///   - earthOrientation: Observed Earth orientation, whose celestial pole offsets and
	///     precision apply to the nutation.
	///   - precision: The precision of the ephemeris, by default ``SeriesPrecision/full``.
	/// - Returns: The events, in order of their instants.
	/// - Throws: A ``Sun/LongitudeError``, as the method taking an ephemeris does.
	public static func longitudeEvents<Scale: Timescale>(_ longitudes: [Angle], from start: Instant<Scale>, to end: Instant<Scale>, context: Scale.Context = Scale.defaultContext, earthOrientation: EarthOrientation = .model, precision: SeriesPrecision = .full) throws(LongitudeError) -> [LongitudeEvent] {
		try longitudeEvents(longitudes, from: start, to: end, context: context, earthOrientation: earthOrientation, ephemeris: BuiltInEphemeris(precision: precision))
	}

	/// Returns the first instant the Sun reaches an ecliptic longitude after an instant.
	///
	/// The search covers at most a year from the instant and evaluates the ephemeris no further
	/// than it needs to bracket the event, so an event just before the end of the ephemeris's
	/// coverage is found. An event within 0.5 s of the instant, as when the instant is an event
	/// found earlier, is taken as at it, not after it.
	///
	/// - Parameters:
	///   - longitude: The longitude, reduced to the right-open interval [0, 360)°.
	///   - instant: The instant to search from.
	///   - context: Observational data for converting `instant` to TT.
	///   - earthOrientation: Observed Earth orientation, whose celestial pole offsets and
	///     precision apply to the nutation.
	///   - ephemeris: The ephemeris of the Sun and the Earth.
	/// - Returns: The event.
	/// - Throws:
	///   - ``Sun/LongitudeError/invalidLongitude`` if the longitude isn't finite.
	///   - ``Sun/LongitudeError/timescaleConversion(_:)`` if `instant` can't be converted to
	///     TT.
	///   - ``Sun/LongitudeError/invalidInterval`` if a year after `instant` can't be
	///     represented.
	///   - ``Sun/LongitudeError/ephemeris(_:)`` if a place of the Sun fails, as for an
	///     ``Observation``, such as for an event past the ephemeris's coverage.
	///   - ``Sun/LongitudeError/longitudeNotFound`` if the longitude isn't reached within a
	///     year after `instant`, as for an ephemeris whose Earth doesn't orbit the Sun as the
	///     Earth does.
	public static func nextLongitudeEvent<E: GeocentricEphemeris, Scale: Timescale>(_ longitude: Angle, after instant: Instant<Scale>, context: Scale.Context = Scale.defaultContext, earthOrientation: EarthOrientation = .model, ephemeris: E) throws(LongitudeError) -> LongitudeEvent {
		let start: Instant<TT>
		do throws(TimescaleConversionError) {
			start = try instant.converted(to: TT.self, sourceContext: context)
		} catch {
			throw .timescaleConversion(error)
		}
		var from = start
		// An event at the start, as when `instant` is an event found earlier, may be found a
		// little after it, within the precision of the two searches, so an event within 0.5 s
		// is taken as at the start, and the search then resumes a day later.
		for _ in 0 ..< 2 {
			let end: Instant<TT>
			do throws(JulianDateError) {
				end = Instant(try from.julianDate.adding(days: year))
			} catch {
				throw .invalidInterval
			}
			let found = try longitudeEvents([longitude], from: from, to: end, context: TT.defaultContext, earthOrientation: earthOrientation, ephemeris: ephemeris, stoppingAfterFirst: true).first
			guard let found else { break }
			if (found.instant.julianDate.daysSinceJ2000 - start.julianDate.daysSinceJ2000) * secondsPerDay > 0.5 {
				return found
			}
			do throws(JulianDateError) {
				from = Instant(try found.instant.julianDate.adding(days: 1))
			} catch {
				throw .invalidInterval
			}
		}
		// The Sun reaches every longitude within a year, unless a custom ephemeris's Earth
		// doesn't orbit the Sun as the Earth does.
		throw .longitudeNotFound
	}

	/// Returns the first instant the Sun reaches an ecliptic longitude after an instant, with
	/// the built-in ephemeris.
	///
	/// - Parameters:
	///   - longitude: The longitude, reduced to the right-open interval [0, 360)°.
	///   - instant: The instant to search from.
	///   - context: Observational data for converting `instant` to TT.
	///   - earthOrientation: Observed Earth orientation, whose celestial pole offsets and
	///     precision apply to the nutation.
	///   - precision: The precision of the ephemeris, by default ``SeriesPrecision/full``.
	/// - Returns: The event.
	/// - Throws: A ``Sun/LongitudeError``, as the method taking an ephemeris does.
	public static func nextLongitudeEvent<Scale: Timescale>(_ longitude: Angle, after instant: Instant<Scale>, context: Scale.Context = Scale.defaultContext, earthOrientation: EarthOrientation = .model, precision: SeriesPrecision = .full) throws(LongitudeError) -> LongitudeEvent {
		try nextLongitudeEvent(longitude, after: instant, context: context, earthOrientation: earthOrientation, ephemeris: BuiltInEphemeris(precision: precision))
	}
}

extension Sun {
	/// The span searched for the next event, in days: a year and more than the margin of a
	/// prediction, so the search reaches the event a year later.
	static let year: Double = 366 + Seasons.margin

	/// Returns longitudes reduced to radians in the right-open interval [0, 2π), in increasing
	/// order, without repeats.
	///
	/// - Throws: ``Sun/LongitudeError/invalidLongitude`` if a longitude isn't finite.
	static func reducedLongitudes(_ longitudes: [Angle]) throws(LongitudeError) -> [Double] {
		var targets = Set<Double>()
		for longitude in longitudes {
			guard longitude.radians.isFinite else { throw .invalidLongitude }
			var reduced = longitude.radians.truncatingRemainder(dividingBy: twoPi)
			if reduced < 0 {
				reduced += twoPi
			}
			// A tiny negative longitude reduces to 2π itself.
			targets.insert(reduced < twoPi ? reduced : 0)
		}
		return targets.sorted()
	}

	/// Returns the instants the Sun reaches some ecliptic longitudes in an interval.
	///
	/// - Parameters:
	///   - longitudes: The longitudes.
	///   - start: The start of the interval.
	///   - end: The end of the interval.
	///   - context: Observational data for converting the interval to TT.
	///   - earthOrientation: Observed Earth orientation.
	///   - ephemeris: The ephemeris of the Sun and the Earth.
	///   - stoppingAfterFirst: Whether to stop at the first event found, without evaluating
	///     the ephemeris for the rest of the interval.
	/// - Returns: The events, in order of their instants.
	/// - Throws: A ``Sun/LongitudeError``, as the public method does.
	static func longitudeEvents<E: GeocentricEphemeris, Scale: Timescale>(_ longitudes: [Angle], from start: Instant<Scale>, to end: Instant<Scale>, context: Scale.Context, earthOrientation: EarthOrientation, ephemeris: E, stoppingAfterFirst: Bool) throws(LongitudeError) -> [LongitudeEvent] {
		let targets = try reducedLongitudes(longitudes)
		let interval: SearchInterval
		do throws(SearchInterval.Failure) {
			interval = try SearchInterval(from: start, to: end, context: context)
		} catch {
			throw LongitudeError(error)
		}
		let search = AngleSearch(length: interval.length, targets: targets, meanMotion: Seasons.meanMotion, margin: Seasons.margin) { (days: Double) throws(LongitudeError) -> AngleSearch<LongitudeError>.Sample in
			let instant: Instant<TT>
			do throws(SearchInterval.Failure) {
				instant = try interval.instant(days)
			} catch {
				throw LongitudeError(error)
			}
			let longitude: Double
			do throws(EphemerisError) {
				longitude = try Seasons.apparentLongitude(at: instant, earthOrientation: earthOrientation, ephemeris: ephemeris)
			} catch {
				throw .ephemeris(error)
			}
			return AngleSearch.Sample(time: min(days, interval.length), instant: instant, angle: longitude)
		}
		return try search.events(stoppingAfterFirst: stoppingAfterFirst).map { LongitudeEvent(longitude: Angle(radians: targets[$0.index]), instant: $0.instant) }
	}
}
