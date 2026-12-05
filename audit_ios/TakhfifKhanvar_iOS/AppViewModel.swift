import Foundation
import SwiftUI
import Combine

@MainActor
final class AppViewModel: ObservableObject {
    @Published var selectedStoreIDs: Set<String> = []
    @Published var searchText = ""
    @Published var sortMode = SortMode.discount
    @Published var isFetching = false
    @Published var isPaused = false
    @Published var isCancelling = false
    @Published var status = "آماده؛ برای دریافت اطلاعات، فروشگاه را انتخاب کنید."
    @Published var progress = 0.0
    @Published var completedPages = 0
    @Published var totalPages = 0
    @Published var errors: [String] = []
    @Published var showRefahNotice = false
    @Published var currentPage = 0

    let cache = LocalCache()
    private var fetchTask: Task<Void, Never>?
    private var cacheSubscription: AnyCancellable?
    private var control: FetchControl?
    private var completedStores = 0
    private var activeStoreCount = 0
    private let productsPerPage = 50

    init() {
        cacheSubscription = cache.objectWillChange.sink { [weak self] _ in
            Task { @MainActor in self?.objectWillChange.send() }
        }
    }

    enum SortMode: Int, CaseIterable, Identifiable {
        case discount = 0
        case saving = 1
        case priceLow = 2
        case priceHigh = 3
        case name = 4

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .discount: return "بیشترین تخفیف"
            case .saving: return "بیشترین میزان صرفه‌جویی"
            case .priceLow: return "ارزان‌ترین قیمت"
            case .priceHigh: return "گران‌ترین قیمت"
            case .name: return "نام کالا"
            }
        }
    }

    private var filteredProducts: [Product] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = cache.products.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch sortMode {
        case .discount:
            return filtered.sorted {
                if $0.discount != $1.discount { return $0.discount > $1.discount }
                let leftSaving = $0.oldPrice - $0.newPrice
                let rightSaving = $1.oldPrice - $1.newPrice
                if leftSaving != rightSaving { return leftSaving > rightSaving }
                if $0.newPrice != $1.newPrice { return $0.newPrice < $1.newPrice }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
        case .saving:
            return filtered.sorted {
                let leftSaving = $0.oldPrice - $0.newPrice
                let rightSaving = $1.oldPrice - $1.newPrice
                if leftSaving != rightSaving { return leftSaving > rightSaving }
                if $0.discount != $1.discount { return $0.discount > $1.discount }
                if $0.newPrice != $1.newPrice { return $0.newPrice < $1.newPrice }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
        case .priceLow:
            return filtered.sorted { $0.newPrice == $1.newPrice ? $0.discount > $1.discount : $0.newPrice < $1.newPrice }
        case .priceHigh:
            return filtered.sorted { $0.newPrice == $1.newPrice ? $0.discount > $1.discount : $0.newPrice > $1.newPrice }
        case .name:
            return filtered.sorted { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).localizedLowercase < $1.name.trimmingCharacters(in: .whitespacesAndNewlines).localizedLowercase }
        }
    }

    var totalMatches: Int { filteredProducts.count }
    var totalPages: Int { max(1, (totalMatches + productsPerPage - 1) / productsPerPage) }
    var visibleProducts: [Product] {
        let safePage = min(max(currentPage, 0), totalPages - 1)
        let start = safePage * productsPerPage
        return Array(filteredProducts.dropFirst(start).prefix(productsPerPage))
    }
    var visibleRangeText: String {
        guard totalMatches > 0 else { return "۰ کالا" }
        let first = currentPage * productsPerPage + 1
        let last = min(first + visibleProducts.count - 1, totalMatches)
        return "\(faNumber(first)) تا \(faNumber(last)) از \(faNumber(totalMatches)) کالا"
    }

    func setRefahSelection(_ enabled: Bool) {
        showRefahNotice = enabled
        if enabled {
            selectedStoreIDs.removeAll()
            status = "دریافت اطلاعیه‌های رفاه هنوز در این نسخه فعال نشده است."
        } else {
            status = "انتخاب فروشگاه‌ها تغییر کرد."
        }
        currentPage = 0
    }

    func setPage(_ page: Int) {
        currentPage = min(max(page, 0), totalPages - 1)
    }

    func resetPage() { currentPage = 0 }

    func startOrPause() {
        guard !isCancelling else { return }
        if isFetching {
            let shouldPause = !isPaused
            isPaused = shouldPause
            status = shouldPause ? "دریافت موقتاً متوقف شد." : "دریافت ادامه پیدا کرد."
            if let control {
                Task {
                    if shouldPause { await control.pause() }
                    else { await control.resume() }
                }
            }
            return
        }
        startFetch()
    }

    private func startFetch() {
        if showRefahNotice {
            status = "دریافت اطلاعیه‌های رفاه هنوز در این نسخه فعال نشده است."
            return
        }
        guard !selectedStoreIDs.isEmpty else {
            status = "ابتدا دست‌کم یک فروشگاه را انتخاب کنید."
            return
        }
        if selectedStoreIDs.contains("okala") && cache.okalaArea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            status = "برای اکالا، نام محله یا محدوده تهران را وارد کنید."
            return
        }

        let adapters: [StoreFetching] = StoreOption.all.filter { selectedStoreIDs.contains($0.id) }.compactMap { option in
            switch option.id {
            case "ofogh": return OfoghStoreAdapter()
            case "okala": return OkalaStoreAdapter()
            case "shahrvand": return ShahrvandStoreAdapter()
            case "etka": return EtkaStoreAdapter()
            default: return nil
            }
        }
        guard !adapters.isEmpty else { return }

        cache.clearProductData()
        cache.saveArea()
        currentPage = 0
        errors = []
        completedPages = 0
        totalPages = 0
        completedStores = 0
        activeStoreCount = adapters.count
        progress = 0
        isFetching = true
        isPaused = false
        isCancelling = false
        status = "آماده‌سازی دریافت اطلاعات…"
        let newControl = FetchControl()
        control = newControl

        fetchTask = Task { [weak self] in
            guard let self else { return }
            for adapter in adapters {
                if Task.isCancelled { break }
                self.status = "در حال دریافت از \(adapter.store.title)…"
                let outcome = await adapter.fetch(area: self.cache.okalaArea, control: newControl) { [weak self] update in
                    await MainActor.run {
                        guard let self, !Task.isCancelled else { return }
                        self.status = update.message
                        self.completedPages = update.completed
                        self.totalPages = update.total
                        self.merge(update.products)
                        let storeFraction = update.total > 0 ? Double(update.completed) / Double(update.total) : 0
                        self.progress = (Double(self.completedStores) + min(1, max(0, storeFraction))) / Double(max(1, self.activeStoreCount))
                    }
                }
                if Task.isCancelled { break }
                switch outcome {
                case .success(let products, let pages):
                    self.merge(products)
                    self.completedPages = pages
                    self.totalPages = pages
                case .partial(let products, let pages, let storeErrors):
                    self.merge(products)
                    self.completedPages = pages
                    self.totalPages = pages
                    self.errors.append(contentsOf: storeErrors.map { "\(adapter.store.title): \($0)" })
                case .failure(let reason):
                    self.errors.append("\(adapter.store.title): \(reason)")
                }
                self.completedStores += 1
                self.progress = Double(self.completedStores) / Double(max(1, self.activeStoreCount))
            }
            if Task.isCancelled {
                self.finishCancelledRun()
                return
            }
            self.isFetching = false
            self.isPaused = false
            self.isCancelling = false
            self.control = nil
            self.fetchTask = nil
            self.cache.saveProducts(self.cache.products)
            if self.errors.isEmpty {
                self.status = "دریافت به پایان رسید؛ \(self.cache.products.count) کالا ذخیره شد."
            } else {
                self.status = "دریافت تمام شد؛ برخی فروشگاه‌ها با خطا روبه‌رو شدند."
            }
        }
    }

    private func merge(_ incoming: [Product]) {
        guard !incoming.isEmpty else { return }
        var byID: [String: Product] = [:]
        for product in cache.products { byID[product.id] = product }
        for product in incoming where product.isValidDiscount { byID[product.id] = product }
        cache.saveProducts(Array(byID.values))
    }

    private func finishCancelledRun() {
        isFetching = false
        isPaused = false
        isCancelling = false
        control = nil
        fetchTask = nil
        status = "دریافت لغو شد. کالاهای دریافت‌شده حفظ شدند."
    }

    private func stopFetchAndWait() async {
        guard isFetching else { return }
        isCancelling = true
        let activeControl = control
        let activeTask = fetchTask
        await activeControl?.cancel()
        activeTask?.cancel()
        await activeTask?.value
        if isFetching { finishCancelledRun() }
    }

    func cancelFetch() {
        guard isFetching, !isCancelling else { return }
        Task { await stopFetchAndWait() }
    }

    func clearProducts() {
        Task {
            await stopFetchAndWait()
            cache.clearProductData()
            currentPage = 0
            progress = 0
            completedPages = 0
            totalPages = 0
            errors = []
            status = "اطلاعات کالاها پاک شد."
        }
    }

    func restartAppData() {
        Task {
            await stopFetchAndWait()
            cache.clearAll()
            selectedStoreIDs = []
            showRefahNotice = false
            searchText = ""
            sortMode = .discount
            currentPage = 0
            progress = 0
            completedPages = 0
            totalPages = 0
            errors = []
            status = "برنامه به حالت اولیه برگشت."
        }
    }

    private func faNumber(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fa_IR")))
    }
}
