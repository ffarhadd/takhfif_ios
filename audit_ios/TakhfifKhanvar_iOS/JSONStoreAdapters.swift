import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// این فایل منطق دو اتصال JSONمحور سورس اندروید را به Swift منتقل می‌کند.
// نکته: پیش از استفاده واقعی باید پاسخ زنده سرویس‌ها آزمایش شود.

private enum StoreHTTP {
    static func getText(_ urlString: String, headers: [String: String] = [:], timeout: TimeInterval = 20) async throws -> String {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/json;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "TakhfifKhanvar.HTTP", code: code, userInfo: [NSLocalizedDescriptionKey: "پاسخ نامعتبر از سرور (\(code))"])
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func getJSON(_ urlString: String, headers: [String: String] = [:], timeout: TimeInterval = 25) async throws -> [String: Any] {
        let text = try await getText(urlString, headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8), let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(domain: "TakhfifKhanvar.JSON", code: 1, userInfo: [NSLocalizedDescriptionKey: "ساختار پاسخ JSON معتبر نیست."])
        }
        if (object["success"] as? Bool) == false || (object["isSuccess"] as? Bool) == false {
            throw NSError(domain: "TakhfifKhanvar.API", code: 2, userInfo: [NSLocalizedDescriptionKey: (object["errorMessage"] as? String) ?? (object["message"] as? String) ?? "پاسخ ناموفق از فروشگاه"])
        }
        return object
    }
}

enum StoreText {
    static func digits(_ value: String) -> String {
        value.map { character in
            switch character {
            case "۰"..."۹": return String(UnicodeScalar(character.unicodeScalars.first!.value - 0x06F0 + 48)!)
            case "٠"..."٩": return String(UnicodeScalar(character.unicodeScalars.first!.value - 0x0660 + 48)!)
            default: return String(character)
            }
        }.joined()
    }

    static func clean(_ value: String) -> String {
        value.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func number(_ value: Any?) -> Int64? {
        guard let value, !(value is NSNull) else { return nil }
        let normalized = digits(String(describing: value))
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "٬", with: "")
            .replacingOccurrences(of: "٪", with: "")
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let doubleValue = Double(normalized), doubleValue.isFinite,
              doubleValue >= Double(Int64.min), doubleValue <= Double(Int64.max) else { return nil }
        return Int64(doubleValue)
    }

    static func productName(_ object: [String: Any]) -> String {
        let preferred = ["productname", "product_name", "producttitle", "product_title", "mainTitle", "main_title", "title", "name", "displayName", "display_name", "persianName", "persian_name", "faName", "fa_name", "label", "seoTitle", "seo_title", "caption"]
        let nested: Set<String> = ["product", "productinfo", "product_info", "productdetail", "product_detail", "detail", "details", "data", "item", "attributes", "specifications"]
        func visit(_ value: [String: Any], depth: Int) -> [String] {
            guard depth <= 5 else { return [] }
            var candidates: [String] = []
            for key in preferred {
                if let pair = value.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame }), let text = pair.value as? String {
                    candidates.append(text)
                }
            }
            for (key, child) in value where nested.contains(key.lowercased()) {
                if let dictionary = child as? [String: Any] { candidates += visit(dictionary, depth: depth + 1) }
                if let array = child as? [[String: Any]], depth < 4 { array.forEach { candidates += visit($0, depth: depth + 1) } }
            }
            return candidates
        }
        return visit(object, depth: 0).map(clean).first(where: isUsableName) ?? ""
    }

    static func isUsableName(_ value: String) -> Bool {
        let name = clean(value).lowercased()
        let invalid: Set<String> = ["ناموجود", "موجود نیست", "موجودی ندارد", "نامشخص", "بدون نام", "نام کالا", "کالا", "محصول", "محصول ناموجود", "unavailable", "not available", "out of stock", "null", "undefined", "n/a"]
        guard (2...220).contains(name.count), !invalid.contains(name),
              !name.contains("ناموجود"), !name.contains("موجود نیست"),
              !name.contains("not available"), !name.contains("out of stock") else { return false }
        return !name.allSatisfy { $0.isNumber || $0.isWhitespace || ",٬.-٪%".contains($0) }
    }
}

private func emit(_ store: StoreOption, _ message: String, _ done: Int, _ total: Int, _ products: [Product], _ callback: @Sendable (StoreFetchProgress) async -> Void) async {
    await callback(StoreFetchProgress(storeID: store.id, message: message, completed: done, total: total, products: products))
}

// MARK: - Etka
struct EtkaStoreAdapter: StoreFetching {
    let store = StoreOption.all.first { $0.id == "etka" }!
    private let base = "https://etkaline.ir"
    private let start = "https://etkaline.ir/search/product-collection%20/760?sortType=2"

    func fetch(area: String, control: FetchControl, onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void) async -> StoreFetchOutcome {
        do {
            try await control.checkpoint()
            await emit(store, "اتکا: دریافت فهرست تخفیف‌ها", 0, 1, [], onProgress)
            let firstHTML = try await request(start)
            guard let first = parseSearch(firstHTML) else { throw failure("اطلاعات فهرست کالاها در پاسخ اتکالاین پیدا نشد.") }
            let total = min(max(first.pageCount, 1), 2000)
            var found: [String: Product] = [:]
            collect(first, into: &found)
            await emit(store, "اتکا: بررسی صفحه ۱ از \(total)", 1, total, Array(found.values), onProgress)
            if total == 1 {
                guard !found.isEmpty else { throw failure("در صفحه اتکا کالای تخفیف‌دار معتبر پیدا نشد.") }
                return .success(products: Array(found.values), pagesChecked: 1)
            }

            var pageKey: String?
            var pageTwo: SearchPage?
            for candidate in ["page", "page[]", "pageNumber", "pageIndex", "currentPage", "Page"] {
                try await control.checkpoint()
                if let html = try? await request(withQuery(start, key: candidate, value: 2)),
                   let parsed = parseSearch(html), parsed.page == 2 {
                    pageKey = candidate; pageTwo = parsed; break
                }
            }
            guard let key = pageKey, let second = pageTwo else { throw failure("روش صفحه‌بندی اتکالاین شناسایی نشد؛ برای جلوگیری از اعلام نتیجه ناقص، دریافت متوقف شد.") }
            collect(second, into: &found)
            await emit(store, "اتکا: بررسی صفحه ۲ از \(total)", 2, total, Array(found.values), onProgress)
            var failed: [String] = []
            var completed = 2
            if total > 2 {
                // مانند نسخه اندروید، حداکثر سه صفحه هم‌زمان درخواست می‌شوند.
                for startPage in stride(from: 3, through: total, by: 3) {
                    try await control.checkpoint()
                    let pageNumbers = Array(startPage...min(startPage + 2, total))
                    let responses = await withTaskGroup(of: (Int, String?).self, returning: [(Int, String?)].self) { group in
                        for page in pageNumbers {
                            group.addTask { (page, try? await self.request(self.withQuery(self.start, key: key, value: page))) }
                        }
                        var values: [(Int, String?)] = []
                        for await value in group { values.append(value) }
                        return values.sorted { $0.0 < $1.0 }
                    }
                    for (page, html) in responses {
                        try await control.checkpoint()
                        if let html, let data = parseSearch(html), data.page == page {
                            collect(data, into: &found)
                        } else {
                            failed.append("صفحه \(page): پاسخ معتبر دریافت نشد.")
                        }
                        completed += 1
                        await emit(store, "اتکا: بررسی \(completed) از \(total) صفحه", completed, total, Array(found.values), onProgress)
                    }
                }
            }
            try await control.checkpoint()
            guard !found.isEmpty else { throw failure("در صفحه‌های بررسی‌شده کالای تخفیف‌دار معتبر پیدا نشد.") }
            return failed.isEmpty ? .success(products: Array(found.values), pagesChecked: completed) : .partial(products: Array(found.values), pagesChecked: completed, errors: failed)
        } catch { return .failure(reason: error.localizedDescription) }
    }

    private struct SearchPage { let page: Int; let pageCount: Int; let products: [[String: Any]] }
    private func request(_ url: String) async throws -> String {
        var last: Error = failure("درخواست اتکا ناموفق بود.")
        for _ in 0..<2 {
            do { return try await StoreHTTP.getText(url, headers: ["Accept-Language": "fa-IR,fa;q=0.9,en;q=0.7", "Referer": base + "/"], timeout: 15) }
            catch { last = error }
        }
        throw last
    }
    private func parseSearch(_ html: String) -> SearchPage? {
        let pattern = "(?is)<script[^>]*id\\s*=\\s*[\\\"']__NEXT_DATA__[\\\"'][^>]*>(.*?)</script>"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let range = Range(match.range(at: 1), in: html),
              let data = String(html[range]).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = root["props"] as? [String: Any], let pageProps = props["pageProps"] as? [String: Any],
              let search = pageProps["search"] as? [String: Any], let products = search["products"] as? [[String: Any]] else { return nil }
        return SearchPage(page: (search["page"] as? Int) ?? 1, pageCount: (search["pageCount"] as? Int) ?? 1, products: products)
    }
    private func collect(_ page: SearchPage, into output: inout [String: Product]) {
        for item in page.products {
            let name = StoreText.productName(item)
            guard (2...220).contains(name.count), let old = StoreText.number(item["mainPrice"]), let new = StoreText.number(item["offPrice"]), old > new, new > 0 else { continue }
            if (item["isExist"] as? Bool) == false || (item["isEnabled"] as? Bool) == false { continue }
            let calculated = Double(old - new) * 100 / Double(old)
            let reported = StoreText.number(item["offPrecent"]).map(Double.init)
            let discount = Int((reported != nil && reported! > 0 && abs(reported! - calculated) <= 2) ? reported!.rounded() : calculated.rounded())
            guard (1...99).contains(discount) else { continue }
            let url = productURL(item)
            let product = Product(name: name, oldPrice: old, newPrice: new, discount: discount, source: "اتکا", storeUrl: base + "/", productUrl: url)
            output[name + "|" + String(new)] = product
        }
    }
    private func productURL(_ item: [String: Any]) -> String {
        for key in ["productUrl", "url", "link", "webUrl", "href"] {
            guard let value = item[key] as? String, !value.isEmpty, value != "null" else { continue }
            if value.hasPrefix("http://") || value.hasPrefix("https://") { return value }
            if value.hasPrefix("/") { return base + value }
        }
        return ""
    }
    private func withQuery(_ url: String, key: String, value: Int) -> String {
        var components = URLComponents(string: url)!
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: key, value: String(value))]
        return components.url?.absoluteString ?? url
    }
}

// MARK: - Okala
struct OkalaStoreAdapter: StoreFetching {
    let store = StoreOption.all.first { $0.id == "okala" }!
    private let api = "https://apigateway.okala.com/api"
    private let site = "https://www.okala.com/"

    func fetch(area: String, control: FetchControl, onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void) async -> StoreFetchOutcome {
        do {
            try await control.checkpoint()
            guard !area.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw failure("محدوده اکالا مشخص نشده است.") }
            await emit(store, "اکالا: یافتن مختصات محدوده", 0, 1, [], onProgress)
            let cities = try await get("/voyager/C/Location/GetCitiesForReact")["data"] as? [[String: Any]] ?? []
            guard let tehran = cities.first(where: { normalized($0["name"] as? String ?? "") == normalized("تهران") }),
                  let district = tehran["name"] as? String else { throw failure("شهر تهران در فهرست مکان‌یابی اکالا پیدا نشد.") }
            let location = try await get("/parsimap/forward", params: ["searchText": area, "district": district, "onlyInDistrict": "false"])
            guard (location["status"] as? String) == "OK", let candidates = location["results"] as? [[String: Any]],
                  let center = candidates.first?["geo_location"] as? [String: Any],
                  let coordinates = center["center"] as? [String: Any],
                  let lat = coordinates["lat"] as? Double, let lon = coordinates["lng"] as? Double else {
                throw failure("محدوده واردشده در اکالا پیدا نشد؛ نام محله را دقیق‌تر وارد کنید.")
            }
            try await control.checkpoint()
            await emit(store, "اکالا: یافتن فروشگاه فعال نزدیک محدوده", 0, 1, [], onProgress)
            let nearby = try await get("/opex/v4/stores/nearby", params: ["latitude": String(lat), "longitude": String(lon)])
            let data = nearby["data"] as? [String: Any] ?? [:]
            let stores = data["stores"] as? [[String: Any]] ?? []
            let selected = stores.first { row in
                let slot = row["earliestSlot"] as? [String: Any]
                return (slot?["isClosed"] as? Bool) != true && ((row["storeId"] as? Int) ?? 0) > 0
            }
            guard let storeID = selected?["storeId"] else { throw failure("فروشگاه فعال اکالا برای این محدوده پیدا نشد.") }
            await emit(store, "اکالا: دریافت دسته‌بندی‌های فروشگاه", 0, 1, [], onProgress)
            let categoryResponse = try await get("/unicorn/v3/categories/nearby", params: ["sId": String(describing: storeID), "ch": "false"])
            let categoryData = categoryResponse["data"] as? [String: Any] ?? [:]
            let categories = (categoryData["categories"] as? [[String: Any]] ?? []).filter {
                let slug = $0["latinName"] as? String ?? ""
                return !slug.isEmpty && slug.lowercased() != "tobacco"
            }
            guard !categories.isEmpty else { throw failure("فهرست دسته‌بندی‌های اکالا خالی است.") }
            var products: [String: Product] = [:]
            for (index, category) in categories.enumerated() {
                try await control.checkpoint()
                let slug = category["latinName"] as? String ?? ""
                let title = category["name"] as? String ?? slug
                await emit(store, "اکالا: بررسی دسته «\(title)»", index, categories.count, Array(products.values), onProgress)
                let body = try await get("/unicorn/v2/products/store/\(storeID)", params: ["slug": slug, "Sort": "2"])
                let rows = body["data"] as? [[String: Any]] ?? []
                for row in rows {
                    let name = StoreText.productName(row)
                    let id = (row["id"] as? Int) ?? (row["productId"] as? Int) ?? 0
                    let oldRial = (row["price"] as? NSNumber)?.doubleValue ?? 0
                    let newRial = (row["okPrice"] as? NSNumber)?.doubleValue ?? 0
                    let discount = (row["discountPercent"] as? Int) ?? 0
                    let quantity = (row["quantity"] as? Int) ?? 0
                    let hasQuantity = (row["hasQuantity"] as? Bool) ?? (quantity > 0)
                    guard StoreText.isUsableName(name), id > 0, oldRial > newRial, newRial > 0, discount > 0,
                          hasQuantity, (row["supplyStatus"] as? Int) != 2 else { continue }
                    let oldToman = Int64(oldRial / 10), newToman = Int64(newRial / 10)
                    guard oldToman > newToman, newToman > 0 else { continue }
                    let product = Product(name: name, oldPrice: oldToman, newPrice: newToman, discount: discount, source: "اکالا", storeUrl: site, productUrl: productURL(row))
                    products[String(id)] = product
                }
                await emit(store, "اکالا: بررسی \(index + 1) از \(categories.count) دسته", index + 1, categories.count, Array(products.values), onProgress)
            }
            try await control.checkpoint()
            guard !products.isEmpty else { throw failure("در دسته‌های بررسی‌شده کالای تخفیف‌دارِ موجود پیدا نشد.") }
            return .success(products: Array(products.values), pagesChecked: categories.count)
        } catch { return .failure(reason: error.localizedDescription) }
    }

    private func get(_ path: String, params: [String: String] = [:]) async throws -> [String: Any] {
        var components = URLComponents(string: api + path)!
        if !params.isEmpty { components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) } }
        let headers = ["Accept": "application/json", "Accept-Language": "fa-IR,fa;q=0.9,en;q=0.8", "Origin": "https://www.okala.com", "Referer": site, "source": "okala", "ui-version": "2.0", "x-user-unique-id": UUID().uuidString]
        return try await StoreHTTP.getJSON(components.url!.absoluteString, headers: headers)
    }
    private func normalized(_ value: String) -> String { value.replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(of: "ك", with: "ک").trimmingCharacters(in: .whitespacesAndNewlines) }
    private func productURL(_ row: [String: Any]) -> String {
        for key in ["productUrl", "url", "link", "webUrl", "slug"] {
            guard let value = row[key] as? String, !value.isEmpty, value != "null" else { continue }
            if value.hasPrefix("http://") || value.hasPrefix("https://") { return value }
            if value.hasPrefix("/") { return site.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + value }
        }
        return ""
    }
}

private func failure(_ message: String) -> NSError {
    NSError(domain: "TakhfifKhanvar.Store", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}
