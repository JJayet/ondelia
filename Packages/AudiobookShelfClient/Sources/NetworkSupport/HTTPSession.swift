import Foundation

/// The `URLSession` every request to a server or to Hardcover goes through.
///
/// Task-local, so a test can stand a stub in for the network around the code it runs, without
/// touching what the rest of the suite uses at the same time.
public enum HTTPSession {
    @TaskLocal public static var current: URLSession = withoutCookies

    /// Without cookies: an AudiobookShelf server also sets the refresh token as one, for its web
    /// client, and prefers it over the header when signing out. Cookies are shared by all ports
    /// of a host, so with two servers on one machine that ended the other one's session.
    private static let withoutCookies: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()
}
