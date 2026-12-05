import Foundation

struct StoreFetchProgress {
    let storeID: String
    let message: String
    let completed: Int
    let total: Int
    let products: [Product]
}

enum StoreFetchOutcome {
    case success(products: [Product], pagesChecked: Int)
    case partial(products: [Product], pagesChecked: Int, errors: [String])
    case failure(reason: String)
}

/// قرارداد مشترک برای اتصال مستقیم و فقط خواندنی به فروشگاه‌ها.
protocol StoreFetching {
    var store: StoreOption { get }
    func fetch(
        area: String,
        control: FetchControl,
        onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void
    ) async -> StoreFetchOutcome
}

/// تا زمان انتقال و آزمایش واقعی هر اتصال، نتیجه باید «پیاده‌سازی نشده» باشد؛
/// هرگز نباید به‌صورت دریافت موفقِ بدون کالا گزارش شود.
struct NotImplementedStore: StoreFetching {
    let store: StoreOption

    func fetch(
        area: String,
        control: FetchControl,
        onProgress: @escaping @Sendable (StoreFetchProgress) async -> Void
    ) async -> StoreFetchOutcome {
        .failure(reason: "اتصال \(store.title) هنوز به نسخه آیفون منتقل و آزمایش نشده است.")
    }
}
