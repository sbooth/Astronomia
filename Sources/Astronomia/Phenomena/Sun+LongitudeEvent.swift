//
// SPDX-FileCopyrightText: 2027 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

extension Sun {
	/// An instant when the Sun's apparent geocentric ecliptic longitude, in the true ecliptic
	/// and equinox of date, reaches a longitude.
	///
	/// ```swift
	/// for event in try Sun.longitudeEvents([.degrees(45), .degrees(135)], from: start, to: end) {
	/// 	print(event.longitude.degrees, event.instant)
	/// }
	/// ```
	public struct LongitudeEvent: Hashable, Sendable {
		/// The longitude, in the right-open interval [0, 360)°.
		public let longitude: Angle
		/// The instant the Sun reaches it.
		public let instant: Instant<TT>

		/// Creates an event.
		init(longitude: Angle, instant: Instant<TT>) {
			self.longitude = longitude
			self.instant = instant
		}
	}
}
