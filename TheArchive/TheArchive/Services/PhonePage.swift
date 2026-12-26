import Foundation

/// A request to the phone page, as it comes over the network.
nonisolated struct HTTPMessage: Equatable {
    let method: String
    let path: String
    let body: String

    /// Nil until all of it has arrived.
    init?(_ data: Data) {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: data[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let line = head[0].split(separator: " ")
        guard line.count >= 2 else { return nil }
        let length = head.dropFirst().lazy.compactMap { header -> Int? in
            let parts = header.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, parts[0].lowercased() == "content-length" else { return nil }
            return Int(parts[1].trimmingCharacters(in: .whitespaces))
        }.first ?? 0
        let content = data[end.upperBound...]
        guard length >= 0, content.count >= length else { return nil }
        method = String(line[0])
        path = String(line[1].prefix { $0 != "?" })
        body = String(decoding: content.prefix(length), as: UTF8.self)
    }

    static func response(status: String = "200 OK", type: String = "text/plain", fileName: String? = nil,
                         body: String) -> Data {
        let content = Data(body.utf8)
        var head = "HTTP/1.1 \(status)\r\nContent-Type: \(type); charset=utf-8\r\nContent-Length: \(content.count)\r\n"
        if let fileName { head += "Content-Disposition: attachment; filename=\"\(fileName)\"\r\n" }
        return Data((head + "Cache-Control: no-store\r\nConnection: close\r\n\r\n").utf8) + content
    }
}

/// What the phone page says.
nonisolated enum PhonePage {

    static func outcome(_ count: Int) -> String {
        switch count {
        case 0:  return "No titles found in there. If an import is still running, wait for it to finish."
        case 1:  return "Got 1 title. The TV shows how it goes."
        default: return "Got \(count) titles. The TV shows how it goes."
        }
    }

    static func form(code: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>The Archivist</title>
        <style>
        body { background: #0a0806; color: #e8dcc8; font: 17px/1.5 "Courier Prime", Courier, monospace;
               max-width: 640px; margin: 0 auto; padding: 28px 20px 60px; }
        h1 { color: #c8973a; font: italic 34px "Playfair Display", Georgia, serif; margin: 0 0 20px; }
        h2 { font-size: 17px; margin: 34px 0 6px; }
        p { color: #b3a48c; margin: 0 0 14px; }
        textarea { box-sizing: border-box; width: 100%; height: 240px; background: #110e0b; color: inherit;
                   border: 1px solid #4a3d2c; border-radius: 8px; padding: 12px; font: inherit; }
        button, a.button, label.button { display: block; box-sizing: border-box; width: 100%; margin-top: 12px; padding: 14px;
                 border: 1px solid #c8973a; border-radius: 8px; background: none; color: #c8973a; font: inherit;
                 font-weight: bold; text-align: center; text-decoration: none; cursor: pointer; }
        button.main { background: #c8973a; color: #000; }
        button:disabled { opacity: .5; }
        input[type=file] { position: absolute; opacity: 0; width: 1px; height: 1px; }
        input[type=file]:focus-visible + label { outline: 3px solid #e8dcc8; }
        #outcome { color: #e8dcc8; min-height: 1.5em; margin-top: 16px; }
        </style></head><body>
        <h1>The Archivist</h1>
        <h2><label for="titles">Add titles to the TV</label></h2>
        <p>Paste one per line: titles with their year, like “Laura (1944)”, or links from CheapCharts or Apple.
        Files work too: one saved from here, or an export from Letterboxd or a spreadsheet.</p>
        <textarea id="titles" autocapitalize="words" spellcheck="false" placeholder="Laura (1944)&#10;Columbo, Season 1"></textarea>
        <input type="file" id="file" accept=".csv,.txt,.tsv,text/*"><label class="button" for="file">Choose a File</label>
        <button class="main" data-as="owned">Add as Owned</button>
        <button data-as="wanted">Add as Wanted</button>
        <p id="outcome" role="status"></p>
        <h2>Save your library</h2>
        <p>A spreadsheet of everything in it. Adding that file here again puts it all back.</p>
        <a class="button" href="/\(code)/library.csv">Save as a Spreadsheet</a>
        <script>
        const titles = document.getElementById("titles"), outcome = document.getElementById("outcome");
        const buttons = document.querySelectorAll("button");
        document.getElementById("file").onchange = async e => {
          const file = e.target.files[0];
          if (file) { titles.value = await file.text(); outcome.textContent = "Ready to add " + file.name + "."; }
        };
        buttons.forEach(button => button.onclick = async () => {
          if (!titles.value.trim()) { outcome.textContent = "Paste some titles first."; return; }
          buttons.forEach(b => b.disabled = true);
          try {
            const answer = await fetch("/\(code)/" + button.dataset.as, { method: "POST", body: titles.value });
            outcome.textContent = await answer.text();
          } catch { outcome.textContent = "The TV didn’t answer. Is its import page still open?"; }
          buttons.forEach(b => b.disabled = false);
        });
        </script></body></html>
        """
    }
}
