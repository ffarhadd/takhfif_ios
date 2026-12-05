import Foundation
import Combine

/// نگهداری محلی کالاها و محدوده اکالا، مطابق کلیدهای منطقی سورس اندروید.
@MainActor
final class LocalCache: ObservableObject {
    @Published private(set) var products: [Product] = []
    @Published var okalaArea: String

    private let defaults: UserDefaults
    private let productsKey = "products_json"
    private let areaKey = "okala_area"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.okalaArea = defaults.string(forKey: areaKey) ?? ""
        if let data = defaults.data(forKey: productsKey),
           let saved = try? JSONDecoder().decode([Product].self, from: data) {
            self.products = saved.filter(\.isValidDiscount)
        }
    }

    func saveProducts(_ newProducts: [Product]) {
        products = newProducts.filter(\.isValidDiscount)
        if let data = try? JSONEncoder().encode(products) {
            defaults.set(data, forKey: productsKey)
        }
    }

    func saveArea() { defaults.set(okalaArea, forKey: areaKey) }

    /// پاک‌سازی نتایج؛ انتخاب‌ها و محدوده اکالا حفظ می‌شوند.
    func clearProductData() {
        products = []
        defaults.removeObject(forKey: productsKey)
    }

    /// پاک‌سازی کامل داده‌ها و تنظیمات برنامه.
    func clearAll() {
        products = []
        okalaArea = ""
        defaults.removeObject(forKey: productsKey)
        defaults.removeObject(forKey: areaKey)
    }
}
