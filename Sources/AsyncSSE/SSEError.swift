import Foundation

/// Errors thrown into an ``SSEClient`` stream.
public enum SSEError: Error, Equatable {
    /// The server responded with a non-2xx status code before the stream began.
    case httpStatus(Int)
}
