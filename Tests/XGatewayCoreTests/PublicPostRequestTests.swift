import Foundation
import XCTest
@testable import XGatewayCore

final class PublicPostRequestTests: XCTestCase {
    private func parameters(_ query: String) throws -> [String: String] {
        let url = try xAPIURL(path: "/2/tweets", query: query)
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    func testOrdinaryReadRequestsExcludePrivateMetricsAndPreserveExpansions() throws {
        let requests = [
            tweetLookupQuery,
            timelineQueryItems(["ids": "123,456"]),
            extendedPostPageQuery(maxResults: 5, paginationToken: "opaque+/="),
            timelineQueryItems(["query": "public search", "since_id": "123"])
        ]
        for query in requests {
            let values = try parameters(query)
            let fields = Set((values["tweet.fields"] ?? "").split(separator: ",").map(String.init))
            XCTAssertTrue(fields.contains("public_metrics"))
            XCTAssertTrue(fields.isDisjoint(with: ["organic_metrics", "promoted_metrics", "non_public_metrics"]))
            XCTAssertEqual(values["expansions"], "author_id,attachments.media_keys,referenced_tweets.id")
            XCTAssertTrue((values["media.fields"] ?? "").contains("url"))
        }
        let page = try parameters(extendedPostPageQuery(maxResults: 5, paginationToken: "opaque+/="))
        XCTAssertEqual(page["max_results"], "5")
        XCTAssertEqual(page["pagination_token"], "opaque+/=")
        XCTAssertEqual(try parameters(timelineQueryItems(["ids": "123,456"]))["ids"], "123,456")
    }

    func testLikedPostSelectionOmitsUnrequestedUserAndMediaExpansions() throws {
        let op = try parseSupportedOperation(
            document: #"query { likedPosts(userId: "123", maxResults: 10) { posts { id text quote { id text } repost { id text } } } }"#,
            operationType: .query
        )
        guard case .likedPosts(_, let maximum, let token, let options, _) = op else {
            return XCTFail("Expected liked-post operation")
        }
        let values = try parameters(extendedPostPageQuery(maxResults: maximum, paginationToken: token, readOptions: options))
        XCTAssertEqual(values["expansions"], "referenced_tweets.id")
        XCTAssertNil(values["user.fields"])
        XCTAssertNil(values["media.fields"])

        let memory = try XGatewayUserMemory(json: "[]")
        let url = try xAPIURL(path: "/2/users/123/liked_tweets",
                              query: extendedPostPageQuery(maxResults: maximum, paginationToken: token, readOptions: options))
        var requestedPaths: [String] = []
        _ = try memory.read(url: url) { request in
            requestedPaths.append(request.path)
            return ["data": [["id": "10", "author_id": "20"]]]
        }
        XCTAssertEqual(requestedPaths, ["/2/users/123/liked_tweets"])
    }

    func testSearchSelectionPreservesAuthorsAndMediaWhenSelected() throws {
        let op = try parseSupportedOperation(
            document: #"query { searchPosts(query: "from:example") { posts { author { username } quote { media { kind } } } } }"#,
            operationType: .query
        )
        guard case .searchPosts(_, _, _, _, _, _, let options, _) = op else {
            return XCTFail("Expected search operation")
        }
        let values = try parameters(timelineQueryItems([:], includeAuthors: options.includeAuthors, includeMedia: options.includeMedia))
        XCTAssertEqual(values["expansions"], "author_id,attachments.media_keys,referenced_tweets.id")
    }

    func testPrivateMetricsRequireExplicitOptIn() throws {
        let values = try parameters(timelineQueryItems([:], includeOwnerMetrics: true))
        let fields = Set((values["tweet.fields"] ?? "").split(separator: ",").map(String.init))
        XCTAssertTrue(fields.isSuperset(of: ["public_metrics", "organic_metrics", "promoted_metrics"]))
    }
}
