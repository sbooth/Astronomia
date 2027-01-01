//
// SPDX-FileCopyrightText: 2026 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

/// The eclipses of the Sun.
///
/// The eclipses of the Sun by the Moon have a search of an interval,
/// ``eclipses(from:to:context:earthOrientation:precision:radii:)``, and a search for the next
/// after an instant, `nextEclipse(after:)`, with the built-in ephemeris by default or with one
/// given. Each finds an ``Eclipse``: its kind, its greatest eclipse, gamma, and magnitude, the
/// instants when the Moon's shadow touches the Earth, and where the eclipse is greatest, with
/// the path's width and the central duration there. How an eclipse is seen from a site is a
/// ``LocalEclipse``, from ``Observer``'s `localCircumstances(of:)`, and the eclipses visible from
/// a site are from its `visibleSolarEclipses(from:to:)`.
///
/// ```swift
/// for eclipse in try Sun.eclipses(from: start, to: end) where eclipse.kind == .total {
/// 	print(eclipse.greatestEclipse, eclipse.magnitude)
/// }
/// let next = try Sun.nextEclipse(after: instant)
/// ```
///
/// The instants when the Sun reaches ecliptic longitudes, as the cross-quarter days at 45°,
/// 135°, 225°, and 315° or the 24 solar terms of the Chinese calendar at each 15°, have a search
/// of an interval, ``longitudeEvents(_:from:to:context:earthOrientation:precision:)``, and a
/// search for the next after an instant, `nextLongitudeEvent(_:after:)`, with the built-in
/// ephemeris by default or with one given. Each finds a ``LongitudeEvent``: the longitude and
/// the instant. They take the Sun's longitude as ``Seasons`` does, whose equinoxes and solstices
/// are the events at 0°, 90°, 180°, and 270°.
///
/// ```swift
/// let solarTerms = try Sun.longitudeEvents(
/// 	stride(from: 0, to: 360, by: 15).map { .degrees(Double($0)) }, from: start, to: end)
/// let next = try Sun.nextLongitudeEvent(.degrees(45), after: instant)
/// ```
public enum Sun {}
