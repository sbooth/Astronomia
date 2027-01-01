//
// SPDX-FileCopyrightText: 2027 Stephen F. Booth <contact@sbooth.dev>
// SPDX-License-Identifier: MIT
//
// Part of https://github.com/sbooth/Astronomia
//

extension Sun {
	/// Errors that can occur when finding when the Sun reaches an ecliptic longitude.
	public enum LongitudeError: Error, Hashable, Sendable {
		/// The interval ends before it starts.
		case invalidInterval
		/// A longitude isn't finite.
		case invalidLongitude
		/// The interval can't be converted to TT.
		case timescaleConversion(TimescaleConversionError)
		/// The ephemeris failed for an instant in the interval.
		case ephemeris(EphemerisError)
		/// The longitude wasn't reached within a year after the instant, as for an ephemeris
		/// whose Earth doesn't orbit the Sun as the Earth does.
		case longitudeNotFound
	}
}

extension Sun.LongitudeError {
	/// Creates the error for a failure of an interval.
	init(_ failure: SearchInterval.Failure) {
		switch failure {
		case .invalidInterval: self = .invalidInterval
		case let .timescaleConversion(error): self = .timescaleConversion(error)
		}
	}
}
