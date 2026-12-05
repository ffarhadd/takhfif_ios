import Foundation

/// مدل کالا؛ هم‌ارز فیلدهای Product در سورس اندروید
struct Product: Identifiable, Codable, Hashable {
    var id: String { "\(source)|\(productUrl)|\(name)|\(newPrice)" }
    let name: String
    let oldPrice: Int64
    let newPrice: Int64
    let discount: Int
    let source: String
    var storeUrl: String = ""
    var productUrl: String = ""

    var isValidDiscount: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        oldPrice > newPrice && newPrice > 0 && (1...99).contains(discount)
    }
}

struct StoreOption: Identifiable, Hashable {
    let id: String
    let title: String

    static let all: [StoreOption] = [
        .init(id: "ofogh", title: "افق کوروش"),
        .init(id: "okala", title: "اکالا"),
        .init(id: "shahrvand", title: "شهروند"),
        .init(id: "etka", title: "اتکا")
    ]
}
