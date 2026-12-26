"""Writes a sample library of real titles, looked up at Apple, for the walk."""
import json, sys, urllib.request
OWNED = {960891136: "tt0816692", 1520266716: "tt0119217", 300913833: "tt0112697", 311726400: "tt0120382",
         218725367: "tt0099653", 286147467: "tt0177789", 267656434: "tt0101272"}
WANTED = {315584649: 9.99, 286041794: None, 303609201: 3.99, 1520286508: None}
def get(q): return json.load(urllib.request.urlopen("https://itunes.apple.com/lookup?" + q, timeout=20))["results"]
items = []
def add(r, wanted, target=None):
    film = r.get("kind") == "feature-movie"
    n = sum(1 for i in items if (i["type"] == "film") == film) + 1
    k = len(items)
    holding = {"isWanted": wanted, "discs": ["uhd"] if k == 0 else []}
    if target: holding["targetPrice"] = target
    if k == 1: holding.update(stars=5, pricePaid=7.99, lastWatched=780000000, notes="Signed by the director.")
    items.append({"id": f"item-{k}", "catalogID": f"{'MV' if film else 'SV'}-{n:04d}",
        "iTunesID": str(r["trackId"] if film else r["collectionId"]), "title": r["trackName"] if film else r["collectionName"],
        "artworkURL": r["artworkUrl100"].replace("100x100bb", "600x900bb"), "type": "film" if film else "series",
        "year": int(r["releaseDate"][:4]), "genres": [r["primaryGenreName"]], "watched": k in (1, 3),
        "dateAdded": 700000000 + k * 86400, "holding": holding})
films = {r["trackId"]: r for r in get("country=US&id=" + ",".join(map(str, [*OWNED, *WANTED])))}
for i in OWNED: i in films and add(films[i], False)
seasons = [r for r in get("id=271382034&country=US&entity=tvSeason&limit=200") if r.get("collectionType") == "TV Season"]
print("seasons", [(r["collectionName"], r["collectionId"]) for r in seasons])
for want in ("Season 1", "Season 2"):
    r = next((r for r in seasons if r["collectionName"].endswith(want)), None)
    r and add(r, False)
for i, t in WANTED.items(): i in films and add(films[i], True, t)
lists = [{"id": "l1", "name": "Nineties Night", "itemIDs": [i["iTunesID"] for i in items[1:5]]}]
json.dump({"items": items, "lists": lists}, open(sys.argv[1], "w"))
print(len(items), "titles")
