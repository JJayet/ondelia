import Foundation
import Testing
@testable import AudiobookShelfClient

@Suite("AudiobookShelf requests")
struct AudiobookShelfAPITests {
    @Test("Server input is trimmed, gets https when bare, and keeps a proxy path")
    func serverURL() {
        #expect(AudiobookShelfAPI.serverURL(from: " abs.example.com/ ")?.absoluteString == "https://abs.example.com")
        #expect(AudiobookShelfAPI.serverURL(from: "http://192.168.1.2:13378")?.absoluteString == "http://192.168.1.2:13378")
        #expect(AudiobookShelfAPI.serverURL(from: "https://host/abs//")?.absoluteString == "https://host/abs")
        #expect(AudiobookShelfAPI.serverURL(from: "") == nil)
        #expect(AudiobookShelfAPI.serverURL(from: "ftp://host") == nil)
    }

    @Test("The Port field replaces a typed port and is range-checked")
    func serverURLPort() {
        #expect(AudiobookShelfAPI.serverURL(from: "http://nas.local", port: 13378)?.absoluteString == "http://nas.local:13378")
        #expect(AudiobookShelfAPI.serverURL(from: "nas.local:80/abs", port: 8443)?.absoluteString == "https://nas.local:8443/abs")
        #expect(AudiobookShelfAPI.serverURL(from: "nas.local", port: 0) == nil)
        #expect(AudiobookShelfAPI.serverURL(from: "nas.local", port: 70000) == nil)
    }

    @Test("A server's id ignores case, default ports and trailing slashes, not the username")
    func accountID() throws {
        let id = { (url: String, user: String) in
            AudiobookShelfAccount.id(server: try #require(URL(string: url)), username: user)
        }
        #expect(try id("https://ABS.example.com", "jo") == id("https://abs.example.com:443/", "jo"))
        #expect(try id("http://nas:13378", "jo") != id("http://nas:13379", "jo"))
        #expect(try id("https://abs.example.com", "jo") != id("https://abs.example.com", "ann"))
        #expect(try UUID(uuidString: id("https://abs.example.com", "jo")) != nil)
    }

    @Test("Items URL pages by title under the server path")
    func itemsURL() throws {
        let server = try #require(URL(string: "https://host/abs"))
        let url = AudiobookShelfAPI.itemsURL(server: server, library: "lib1", page: 2)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "/abs/api/libraries/lib1/items")
        let query = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        #expect(query["page"] == "2")
        #expect(query["limit"] == String(AudiobookShelfAPI.pageSize))
        #expect(query["sort"] == "media.metadata.title")
    }

    @Test("The author comes from the minified list or from search's expanded authors")
    func authorShapes() throws {
        let minified = #"{"id":"a","media":{"metadata":{"title":"Dune","authorName":"Frank Herbert"},"duration":3600}}"#
        let expanded = #"{"id":"b","media":{"metadata":{"title":"Good Omens","authors":[{"name":"Terry Pratchett"},{"name":"Neil Gaiman"}]}}}"#
        let decoder = JSONDecoder()
        let first = try decoder.decode(AudiobookShelfAPI.Item.self, from: Data(minified.utf8))
        let second = try decoder.decode(AudiobookShelfAPI.Item.self, from: Data(expanded.utf8))
        #expect(first.author == "Frank Herbert")
        #expect(first.media.duration == 3600)
        #expect(second.author == "Terry Pratchett, Neil Gaiman")
        #expect(second.media.duration == nil)
    }

    @Test("So does the narrator, who survives the disk cache")
    func narratorShapes() throws {
        let decoder = JSONDecoder()
        for metadata in [#""narratorName":"Ray Porter, Emma Voix""#, #""narrators":["Ray Porter","Emma Voix"]"#] {
            let json = #"{"id":"a","media":{"metadata":{"title":"Dune",\#(metadata)}}}"#
            let item = try decoder.decode(AudiobookShelfAPI.Item.self, from: Data(json.utf8))
            #expect(item.narrator == "Ray Porter, Emma Voix")
            #expect(try decoder.decode(AudiobookShelfAPI.Item.self, from: JSONEncoder().encode(item)) == item)
        }
        let nobody = #"{"id":"a","media":{"metadata":{"title":"Dune","narratorName":""}}}"#
        #expect(try decoder.decode(AudiobookShelfAPI.Item.self, from: Data(nobody.utf8)).narrator == nil)
    }

    @Test("Stream addresses sit under the server's own path")
    func streamURL() throws {
        let server = try #require(URL(string: "https://host/abs"))
        let url = AudiobookShelfAPI.streamURL(server: server, contentPath: "/api/items/li_a/file/4395")
        #expect(url.absoluteString == "https://host/abs/api/items/li_a/file/4395")
    }

    @Test("An expanded item decodes into tracks, chapters and metadata")
    func playbackDecoding() throws {
        // Shape taken from AudiobookShelf 2.37.
        let json = """
        {"id":"li_a","media":{"duration":210,
          "tracks":[{"index":1,"startOffset":0,"duration":120,"contentUrl":"/api/items/li_a/file/1"},
                    {"index":2,"startOffset":120,"duration":90,"contentUrl":"/api/items/li_a/file/2"}],
          "chapters":[{"id":0,"start":0,"end":120,"title":"Part One"},{"id":1,"start":120,"end":210,"title":"Part Two"}],
          "metadata":{"title":"Dune","authors":[{"id":"x","name":"Frank Herbert"}],"narrators":[]}}}
        """
        let item = try JSONDecoder().decode(AudiobookShelfAPI.PlaybackItem.self, from: Data(json.utf8))
        #expect(item.media.tracks?.map(\.startOffset) == [0, 120])
        #expect(item.media.chapters?.map(\.title) == ["Part One", "Part Two"])
        #expect(item.author == "Frank Herbert")
        #expect(item.narrator == nil)
    }
}
