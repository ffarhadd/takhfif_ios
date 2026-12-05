import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// انتقال منطق خواندن صفحه‌های HTML افق کوروش و شهروند از سورس اندروید.
// این اتصال‌ها فقط اطلاعات عمومی قابل مشاهده را می‌خوانند؛ پاسخ زنده سایت‌ها باید آزمایش شود.

private final class HTMLNode {
    let tag: String
    let attributes: [String: String]
    weak var parent: HTMLNode?
    var children: [HTMLNode] = []
    var parts: [HTMLPart] = []
    init(_ tag: String, _ attributes: [String: String], _ parent: HTMLNode?) {
        self.tag = tag; self.attributes = attributes; self.parent = parent
    }
    var text: String {
        parts.map { part in
            switch part { case .text(let value): return value; case .node(let node): return node.text }
        }.joined()
    }
}
private enum HTMLPart { case text(String), node(HTMLNode) }

private enum StoreHTML {
    private static let voidTags: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]

    static func parse(_ html: String) -> HTMLNode {
        let root = HTMLNode("#root", [:], nil)
        var stack: [HTMLNode] = [root]
        let tokenPattern = "(?s)<!--.*?-->|<![^>]*>|</?[^>]+>|[^<]+"
        let attrPattern = "([\\w:-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let tokenRegex = try? NSRegularExpression(pattern: tokenPattern),
              let attrRegex = try? NSRegularExpression(pattern: attrPattern) else { return root }
        let ns = html as NSString
        for match in tokenRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let token = ns.substring(with: match.range)
            if token.hasPrefix("<!--") || token.hasPrefix("<!") { continue }
            if token.hasPrefix("</") {
                let name = token.replacingOccurrences(of: "^</\\s*([\\w:-]+).*", with: "$1", options: .regularExpression).lowercased()
                if let index = stack.lastIndex(where: { $0.tag == name }), index > 0 { stack.removeSubrange(index...) }
            } else if token.hasPrefix("<") {
                let name = token.replacingOccurrences(of: "^<\\s*([\\w:-]+).*", with: "$1", options: .regularExpression).lowercased()
                guard !name.isEmpty else { continue }
                let tokenNS = token as NSString
                var attrs: [String: String] = [:]
                for item in attrRegex.matches(in: token, range: NSRange(location: 0, length: tokenNS.length)) {
                    guard item.numberOfRanges >= 5 else { continue }
                    let key = tokenNS.substring(with: item.range(at: 1)).lowercased()
                    let valueRange = [2, 3, 4].map { item.range(at: $0) }.first(where: { $0.location != NSNotFound })
                    if let valueRange { attrs[key] = decode(tokenNS.substring(with: valueRange)) }
                }
                let node = HTMLNode(name, attrs, stack.last)
                stack[stack.count - 1].children.append(node)
                stack[stack.count - 1].parts.append(.node(node))
                if !voidTags.contains(name) && !token.hasSuffix("/>") { stack.append(node) }
            } else {
                stack[stack.count - 1].parts.append(.text(decode(token)))
            }
        }
        return root
    }

    static func decode(_ value: String) -> String {
        var result = value.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&#160;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
        let pattern = "&#(x[0-9a-fA-F]+|[0-9]+);"
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = result as NSString
            for match in regex.matches(in: result, range: NSRange(location: 0, length: ns.length)).reversed() {
                let raw = ns.substring(with: match.range(at: 1))
                let number = raw.lowercased().hasPrefix("x") ? UInt32(raw.dropFirst(), radix: 16) : UInt32(raw)
                if let number, let scalar = UnicodeScalar(number) {
                    result = (result as NSString).replacingCharacters(in: match.range, with: String(scalar))
                }
            }
        }
        return result
    }

    static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizedDigits(_ value: String) -> String {
        value.map { character in
            switch character {
            case "۰"..."۹": return String(UnicodeScalar(character.unicodeScalars.first!.value - 0x06F0 + 48)!)
            case "٠"..."٩": return String(UnicodeScalar(character.unicodeScalars.first!.value - 0x0660 + 48)!)
            case "٬": return ","
            default: return String(character)
            }
        }.joined()
    }

    static func amountValues(_ value: String) -> [Int64] {
        let pattern = "(?<!\\d)(?:\\d{1,3}(?:,\\d{3})+|\\d{4,})(?!\\d)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = value as NSString
        var seen = Set<Int64>(), output: [Int64] = []
        for match in regex.matches(in: value, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: match.range).replacingOccurrences(of: ",", with: "")
            if let amount = Int64(raw), amount >= 1000, seen.insert(amount).inserted { output.append(amount) }
        }
        return output
    }

    static func anchors(in root: HTMLNode) -> [HTMLNode] {
        var result: [HTMLNode] = []
        func visit(_ node: HTMLNode) {
            if node.tag == "a", !(node.attributes["href"] ?? "").isEmpty { result.append(node) }
            node.children.forEach(visit)
        }
        visit(root)
        return result
    }

    static func imageAlt(in node: HTMLNode) -> String? {
        if node.tag == "img", let alt = node.attributes["alt"], !alt.isEmpty { return alt }
        for child in node.children { if let value = imageAlt(in: child) { return value } }
        return nil
    }

    static func productName(_ anchor: HTMLNode) -> String {
        let candidates = [anchor.attributes["data-product-name"], anchor.attributes["data-name"], anchor.attributes["aria-label"], anchor.attributes["title"], imageAlt(in: anchor), anchor.text]
        return candidates.compactMap { $0 }.map(clean).first(where: StoreText.isUsableName) ?? ""
    }

    static func absoluteURL(_ href: String, base: String) -> URL? {
        guard let baseURL = URL(string: base), let url = URL(string: href, relativeTo: baseURL)?.absoluteURL,
              let host = url.host?.lowercased(), host == baseURL.host?.lowercased() else { return nil }
        return url
    }

    static func extractDiscount(_ anchor: HTMLNode, storeName: String, storeURL: String, base: String) -> Product? {
        guard let href = anchor.attributes["href"], let url = absoluteURL(href, base: base) else { return nil }
        let name = productName(anchor)
        guard StoreText.isUsableName(name) else { return nil }
        var ancestor = anchor.parent
        for _ in 0..<9 {
            guard let node = ancestor else { break }
            let text = clean(node.text)
            if text.count <= 1400 {
                let normalized = normalizedDigits(text)
                let percentPattern = "(?<!\\d)(\\d{1,2})\\s*[٪%]"
                let percent = (try? NSRegularExpression(pattern: percentPattern))?.firstMatch(in: normalized, range: NSRange(location: 0, length: (normalized as NSString).length)).flatMap {
                    Int((normalized as NSString).substring(with: $0.range(at: 1)))
                }
                let amounts = amountValues(normalized)
                if let percent, amounts.count >= 2 {
                    let oldPrice = amounts[0], newPrice = amounts[amounts.count - 1]
                    if (1...90).contains(percent), oldPrice > newPrice, newPrice > 0 {
                        let expected = Double(oldPrice) * (100.0 - Double(percent)) / 100.0
                        if abs(expected - Double(newPrice)) <= max(5.0, Double(oldPrice) * 0.015) {
                            return Product(name: name, oldPrice: oldPrice, newPrice: newPrice, discount: percent, source: storeName, storeUrl: storeURL, productUrl: url.absoluteString)
                        }
                    }
                    break
                }
            }
            ancestor = node.parent
        }
        return nil
    }
}

private enum HTMLStoreHTTP {
    static func get(_ url: String, headers: [String: String]) async throws -> String {
        guard let address = URL(string: url) else { throw URLError(.badURL) }
        var request = URLRequest(url: address)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "TakhfifKhanvar.HTMLStore", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: "پاسخ نامعتبر از فروشگاه دریافت شد."])
        }
        return String(decoding: data, as: UTF8.self)
    }
}

private func htmlProgress(_ store: StoreOption, _ message: String, _ completed: Int, _ total: Int, _ products: [Product], _ callback: @Sendable (StoreFetchProgress) async -> Void) async {
    await callback(StoreFetchProgress(storeID: store.id, message: message, completed: completed, total: total, products: products))
}

// MARK: افق کوروش
struct OfoghStoreAdapter: StoreFetching {
    let store = StoreOption.all.first { $0.id == "ofogh" }!
    private let base = "https://shop.okcs.com/"
    private let headers = ["Accept-Language": "fa-IR,fa;q=0.9,en;q=0.7"]

    func fetch(area: String, control: FetchControl, onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void) async -> StoreFetchOutcome {
        do {
            try await control.checkpoint()
            await htmlProgress(store, "افق کوروش: دریافت صفحه اصلی", 0, 1, [], onProgress)
            let homepage = try await request(base)
            try await control.checkpoint()
            let root = StoreHTML.parse(homepage)
            var pages: [(url: String, label: String)] = [(base, "صفحه اصلی")]
            var seen: Set<String> = [base]
            for anchor in StoreHTML.anchors(in: root) {
                guard let href = anchor.attributes["href"], let url = StoreHTML.absoluteURL(href, base: base) else { continue }
                let path = url.path.lowercased()
                guard ["/group/", "/category/", "/categories/", "/catalog/"].contains(where: path.contains) else { continue }
                let cleanURL = url.absoluteString.components(separatedBy: "?")[0].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                if seen.insert(cleanURL).inserted, pages.count < 51 { pages.append((cleanURL, String(StoreHTML.clean(anchor.text).prefix(100)))) }
            }
            var products: [String: Product] = [:]
            collect(homepage, into: &products)
            await htmlProgress(store, "افق کوروش: بررسی صفحه ۱ از \(pages.count)", 1, pages.count, Array(products.values), onProgress)
            var failures: [String] = []
            if pages.count > 1 {
                for start in stride(from: 1, to: pages.count, by: 3) {
                    try await control.checkpoint()
                    let window = Array(pages[start..<min(start + 3, pages.count)])
                    let results = await withTaskGroup(of: (String, String?).self, returning: [(String, String?)].self) { group in
                        for page in window { group.addTask { (page.label, try? await self.request(page.url)) } }
                        var values: [(String, String?)] = []
                        for await value in group { values.append(value) }
                        return values
                    }
                    for (label, html) in results {
                        if let html { collect(html, into: &products) } else { failures.append(label) }
                    }
                    let completed = min(start + window.count, pages.count)
                    await htmlProgress(store, "افق کوروش: بررسی \(completed) از \(pages.count) صفحه", completed, pages.count, Array(products.values), onProgress)
                }
            }
            try await control.checkpoint()
            guard !products.isEmpty else { throw NSError(domain: "TakhfifKhanvar.Ofogh", code: 1, userInfo: [NSLocalizedDescriptionKey: "کالای تخفیف‌دار با قیمت معتبر پیدا نشد؛ ممکن است ساختار سایت تغییر کرده باشد."]) }
            return failures.isEmpty ? .success(products: Array(products.values), pagesChecked: pages.count) : .partial(products: Array(products.values), pagesChecked: pages.count, errors: failures)
        } catch { return .failure(reason: error.localizedDescription) }
    }

    private func request(_ url: String) async throws -> String {
        var last: Error = URLError(.cannotLoadFromNetwork)
        for _ in 0..<2 { do { return try await HTMLStoreHTTP.get(url, headers: headers) } catch { last = error } }
        throw last
    }

    private func collect(_ html: String, into output: inout [String: Product]) {
        let root = StoreHTML.parse(html)
        for anchor in StoreHTML.anchors(in: root) {
            guard let href = anchor.attributes["href"], let url = StoreHTML.absoluteURL(href, base: base) else { continue }
            let path = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if path.isEmpty || ["/group/", "/category/", "/categories/", "/catalog/"].contains(where: url.path.lowercased().contains) { continue }
            if let product = StoreHTML.extractDiscount(anchor, storeName: "افق کوروش", storeURL: base, base: base) {
                let key = url.absoluteString.components(separatedBy: "?")[0].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                output[key] = output[key] ?? product
            }
        }
    }
}

// MARK: شهروند
struct ShahrvandStoreAdapter: StoreFetching {
    let store = StoreOption.all.first { $0.id == "shahrvand" }!
    private let base = "https://shahrvand.ir"
    private let endpoint = "https://shahrvand.ir/fa/product.html&pagesize[]=16&order[]=discounts&sort[]=desc&stock[]=1"
    private var headers: [String: String] { ["Accept-Language": "fa-IR,fa;q=0.9,en;q=0.7", "X-Requested-With": "XMLHttpRequest", "Referer": "https://shahrvand.ir/fa/product.html#/pagesize-16/order-discounts/sort-desc/stock-1"] }

    func fetch(area: String, control: FetchControl, onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void) async -> StoreFetchOutcome {
        do {
            try await control.checkpoint()
            await htmlProgress(store, "شهروند: دریافت صفحه نخست", 0, 1, [], onProgress)
            let firstHTML = try await request(pageURL(1))
            let pattern = "data-value\\s*=\\s*[\\\"']page-(\\d+)[\\\"']"
            let total = min(max(matches(pattern, in: firstHTML).compactMap(Int.init).max() ?? 1, 1), 2000)
            var products: [String: Product] = [:]
            collect(firstHTML, into: &products)
            await htmlProgress(store, "شهروند: بررسی صفحه ۱ از \(total)", 1, total, Array(products.values), onProgress)
            var failures: [String] = []
            if total > 1 {
                for start in stride(from: 2, through: total, by: 3) {
                    try await control.checkpoint()
                    let pages = Array(start...min(start + 2, total))
                    let results = await withTaskGroup(of: (Int, String?).self, returning: [(Int, String?)].self) { group in
                        for page in pages { group.addTask { (page, try? await self.request(self.pageURL(page))) } }
                        var values: [(Int, String?)] = []
                        for await value in group { values.append(value) }
                        return values.sorted { $0.0 < $1.0 }
                    }
                    for (page, html) in results {
                        if let html { collect(html, into: &products) } else { failures.append("صفحه \(page)") }
                        try await control.checkpoint()
                        await htmlProgress(store, "شهروند: بررسی صفحه \(page) از \(total)", page, total, Array(products.values), onProgress)
                    }
                }
            }
            try await control.checkpoint()
            guard !products.isEmpty else { throw NSError(domain: "TakhfifKhanvar.Shahrvand", code: 1, userInfo: [NSLocalizedDescriptionKey: failures.isEmpty ? "در صفحه‌های بررسی‌شده کالای تخفیف‌دار معتبر پیدا نشد؛ ممکن است ساختار سایت تغییر کرده باشد." : "دریافت صفحه‌های شهروند ناموفق بود؛ تعداد خطاها: \(failures.count)"]) }
            return failures.isEmpty ? .success(products: Array(products.values), pagesChecked: total) : .partial(products: Array(products.values), pagesChecked: total, errors: failures)
        } catch { return .failure(reason: error.localizedDescription) }
    }

    private func request(_ url: String) async throws -> String {
        var last: Error = URLError(.cannotLoadFromNetwork)
        for _ in 0..<2 { do { return try await HTMLStoreHTTP.get(url, headers: headers) } catch { last = error } }
        throw last
    }

    private func pageURL(_ page: Int) -> String { endpoint + (page > 1 ? "&page[]=\(page)" : "") + "&ajax=ok" }

    private func collect(_ html: String, into output: inout [String: Product]) {
        let root = StoreHTML.parse(html)
        for anchor in StoreHTML.anchors(in: root) {
            guard let href = anchor.attributes["href"], let url = StoreHTML.absoluteURL(href, base: base), url.path.hasPrefix("/fa/product/") else { continue }
            if let product = StoreHTML.extractDiscount(anchor, storeName: "شهروند", storeURL: "\(base)/fa/product.html#/pagesize-16/order-discounts/sort-desc/stock-1", base: base) {
                output[url.absoluteString.components(separatedBy: "?")[0]] = output[url.absoluteString.components(separatedBy: "?")[0]] ?? product
            }
        }
    }

    private func matches(_ pattern: String, in value: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: value, range: NSRange(value.startIndex..., in: value)).compactMap { match in
            guard let range = Range(match.range(at: 1), in: value) else { return nil }
            return String(value[range])
        }
    }
}
