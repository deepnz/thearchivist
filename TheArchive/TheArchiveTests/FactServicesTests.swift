import XCTest
@testable import TheArchive

@MainActor
final class FactServicesTests: XCTestCase {

    // MARK: - CheapCharts

    func test_details_readsFlagsInEveryForm() async throws {
        let json = """
        {"status":"success","results":{"buymovies":[
          {"idInStore":"1","has4K":1,"hasAtmos":0,"hdrFormat":"Dolby Vision","turned4K":"2015-03-17",
           "imdbId":"tt0816692","imdbRating":8.7,"rottenTomatoesRating":73,"isMovieBundle":false},
          {"idInStore":2,"has4K":"0","hasAtmos":true,"hdrFormat":"No HDR","imdbId":"","imdbRating":"7.5","isMovieBundle":1},
          {"idInStore":"3","not_found":true}]}}
        """
        XCTAssertEqual(try PriceService.parseDetails(Data(json.utf8)), [
            .init(storeID: "1", has4K: true, turned4K: "2015-03-17", hdr: "Dolby Vision", imdbID: "tt0816692",
                  imdbRating: 8.7, tomatoes: 73),
            .init(storeID: "2", hasAtmos: true, imdbRating: 7.5, isBundle: true),
        ])
    }

    func test_history_hasItsLowestAndHighest() async throws {
        let json = """
        {"status":"success","results":{"seasons":[{"idInStore":"1","price_history":[
          {"date":"2015-03-17","price":19.99},{"date":"2016-07-16","price":4.99},{"date":"2026-12-18","price":9.99}],
          "lowest_price":{"date":"2016-07-16","price":4.99}}]}}
        """
        let history = try XCTUnwrap(PriceService.parseHistory(Data(json.utf8)).first)
        XCTAssertEqual(history.points.count, 3)
        XCTAssertEqual(history.lowest, PricePoint(date: "2016-07-16", price: 4.99))
        XCTAssertEqual(history.highest, 19.99)
    }

    func test_anErrorAnswer_throws() async {
        let json = Data(#"{"status":"error","message":"no"}"#.utf8)
        XCTAssertThrowsError(try PriceService.parseDetails(json))
        XCTAssertThrowsError(try CheapChartsService.storeIDs(in: json))
    }

    func test_urls_nameTheStorefrontAndTheTitles() async throws {
        let url = try XCTUnwrap(PriceService.historyURL(ids: ["1", "2"], type: .series, country: "de")).absoluteString
        for part in ["Prices.php", "action=getPriceHistory", "country=de", "itemType=seasons", "idInStore=1,2", "quality=hd"] {
            XCTAssertTrue(url.contains(part), part)
        }
    }

    // MARK: - Apple

    func test_lookup_readsPricesShowsAndBundles() async throws {
        let json = """
        {"results":[
          {"wrapperType":"artist","artistId":27,"artistName":"Breaking Bad"},
          {"kind":"feature-movie","trackId":1,"trackName":"Good Will Hunting","artistName":"Gus Van Sant","currency":"USD",
           "trackPrice":4.99,"trackHdPrice":5.99,"collectionId":9,"collectionName":"Iconic Films","collectionHdPrice":19.99,"trackCount":10},
          {"kind":"feature-movie","trackId":2,"trackName":"Gone","trackHdPrice":-1.0},
          {"collectionType":"TV Season","collectionId":3,"collectionName":"Breaking Bad, Season 1","artistId":27,
           "collectionPrice":14.99,"collectionHdPrice":17.99,"trackCount":7,"currency":"EUR"}]}
        """
        let titles = try iTunesLookupService.parse(Data(json.utf8))
        XCTAssertEqual(titles.map(\.id), ["1", "2", "3"], "the show itself is not for sale")
        XCTAssertEqual(titles.map(\.price), [5.99, nil, 17.99])
        XCTAssertEqual(titles[0].bundle, FilmBundle(id: "9", name: "Iconic Films", price: 19.99))
        XCTAssertEqual(titles[0].maker, "Gus Van Sant")
        XCTAssertNil(titles[0].showID)
        XCTAssertEqual(titles[2].showID, "27")
        XCTAssertNil(titles[2].bundle)
    }

    // MARK: - Wikidata

    private func answer(_ rows: [[String: String]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["results": ["bindings": rows.map { $0.mapValues { ["value": $0] } }]])
    }

    func test_people_areRankedAndEachOnce() async throws {
        func row(_ kind: String, _ id: String, _ name: String, _ fame: String) -> [String: String] {
            ["imdb": "tt1", "kind": kind, "x": "http://www.wikidata.org/entity/\(id)", "name": name, "fame": fame]
        }
        let people = try XCTUnwrap(WikidataService.parsePeople(answer([
            row("cast", "Q1", "Topher Grace", "40"), row("cast", "Q2", "Anne Hathaway", "120"),
            row("cast", "Q2", "Anne Hathaway", "120"), row("director", "Q3", "Christopher Nolan", "110"),
            row("oscar", "Q4", "Academy Award for Best Visual Effects", "50"),
        ])).first)
        XCTAssertEqual(people.cast.map(\.name), ["Anne Hathaway", "Topher Grace"])
        XCTAssertEqual(people.directors, [NamedLink(id: "Q3", name: "Christopher Nolan")])
        XCTAssertEqual(people.oscars, 1)
    }

    func test_members_areInOrderWithoutThoseToCome() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let members = try WikidataService.parseMembers(answer([
            ["name": "Toy Story 2", "year": "1999", "imdbID": "tt2", "stores": "12,13"],
            ["name": "Toy Story", "year": "1995", "imdbID": "tt1", "stores": ""],
            ["name": "Toy Story 9", "year": "2031", "imdbID": "tt9"],
        ]), now: now)
        XCTAssertEqual(members.map(\.title), ["Toy Story", "Toy Story 2"])
        XCTAssertEqual(members.map(\.storeIDs), [[], ["12", "13"]])
    }

    func test_queries_takeInNothingButIDs() async throws {
        XCTAssertTrue(WikidataService.peopleQuery(imdbIDs: ["tt1\" } DROP"]).contains("\"tt1DROP\""))
        XCTAssertTrue(try XCTUnwrap(WikidataService.membersQuery(.series("Q1"))).contains("wd:Q1."))
        XCTAssertNil(WikidataService.membersQuery(.show("1")))
    }
}
