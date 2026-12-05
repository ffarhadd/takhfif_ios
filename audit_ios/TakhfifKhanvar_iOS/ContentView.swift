import SwiftUI

struct ContentView: View {
    @StateObject private var model = AppViewModel()
    @State private var showClearConfirmation = false
    @State private var showRestartConfirmation = false
    @State private var showAbout = false
    @State private var selectedProduct: Product?

    private let teal = Color(red: 8/255, green: 127/255, blue: 104/255)
    private let palePink = Color(red: 247/255, green: 223/255, blue: 232/255)

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 12) {
                    Button("درباره برنامه") { showAbout = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(teal)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))

                    storeSelectionCard
                    if model.selectedStoreIDs.contains("okala") { okalaAreaCard }
                    actionCard
                    progressCard
                    resultsSection
                }
                .padding(14)
            }
            .background(palePink.opacity(0.45))
            Rectangle().fill(Color.blue).frame(height: 8)
        }
        .background(palePink.opacity(0.45))
        .tint(teal)
        .onChange(of: model.searchText) { _, _ in model.resetPage() }
        .onChange(of: model.sortMode) { _, _ in model.resetPage() }
        .sheet(item: $selectedProduct) { product in ProductDetailsSheet(product: product) }
        .alert("پاک‌سازی اطلاعات", isPresented: $showClearConfirmation) {
            Button("پاک شود", role: .destructive) { model.clearProducts() }
            Button("انصراف", role: .cancel) {}
        } message: { Text("فقط کالاهای ذخیره‌شده پاک می‌شوند و انتخاب فروشگاه‌ها باقی می‌ماند.") }
        .alert("شروع مجدد برنامه", isPresented: $showRestartConfirmation) {
            Button("شروع مجدد", role: .destructive) { model.restartAppData() }
            Button("انصراف", role: .cancel) {}
        } message: { Text("همه کالاها و تنظیمات ذخیره‌شده پاک می‌شوند.") }
        .alert("درباره تخفیف‌خانوار", isPresented: $showAbout) {
            Button("باشه", role: .cancel) {}
        } message: {
            Text("تخفیف‌خانوار برای گردآوری و نمایش کالاهای تخفیف‌دار فروشگاه‌ها طراحی شده است. اطلاعات به‌صورت مستقیم از وب‌سایت فروشگاه‌ها دریافت می‌شود و ممکن است با تغییر ساختار آن‌ها، دریافت موقتاً ناموفق باشد.")
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("تخفیف‌خانوار").font(.title2.bold())
            Text("یافتن کالاهای تخفیف‌دار فروشگاه‌ها").font(.caption).foregroundStyle(.white.opacity(0.9))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(teal)
    }

    private var storeSelectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("انتخاب فروشگاه‌ها")
            ForEach(StoreOption.all) { store in
                Toggle(store.title, isOn: Binding(
                    get: { model.selectedStoreIDs.contains(store.id) },
                    set: { enabled in
                        if enabled { model.selectedStoreIDs.insert(store.id) }
                        else { model.selectedStoreIDs.remove(store.id) }
                    }
                ))
                .disabled(model.isFetching || model.showRefahNotice)
                .tint(teal)
            }
            Divider()
            Toggle("اطلاعیه‌ها و جشنواره‌های رفاه", isOn: Binding(
                get: { model.showRefahNotice },
                set: { model.setRefahSelection($0) }
            ))
            .disabled(model.isFetching)
            .tint(teal)
            if model.showRefahNotice {
                Text("دریافت اطلاعیه‌های رفاه هنوز در این نسخه پیاده‌سازی نشده است.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button(role: .destructive) { showRestartConfirmation = true } label: {
                Label("شروع مجدد برنامه", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.bordered)
            .disabled(model.isFetching)
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var okalaAreaCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("محدوده دریافت اکالا")
            Text("نام محله یا محدوده را در تهران وارد کنید.")
                .font(.caption).foregroundStyle(.secondary)
            TextField("مثلاً: سعادت‌آباد", text: $model.cache.okalaArea)
                .textFieldStyle(.roundedBorder)
                .onChange(of: model.cache.okalaArea) { _, _ in model.cache.saveArea() }
                .disabled(model.isFetching)
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var actionCard: some View {
        VStack(spacing: 10) {
            Button { model.startOrPause() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "gearshape.2.fill")
                        .rotationEffect(.degrees(model.isFetching && !model.isPaused ? 360 : 0))
                        .animation(
                            model.isFetching && !model.isPaused
                                ? .linear(duration: 1.1).repeatForever(autoreverses: false)
                                : .default,
                            value: model.isFetching && !model.isPaused
                        )
                    Text(primaryActionTitle).fontWeight(.bold)
                }
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(.white)
                .background(teal, in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled((model.selectedStoreIDs.isEmpty && !model.showRefahNotice && !model.isFetching) || model.isCancelling)

            HStack(spacing: 10) {
                Button(role: .destructive) { model.cancelFetch() } label: {
                    Label("لغو دریافت", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
                .disabled(!model.isFetching || model.isCancelling)

                Button { showClearConfirmation = true } label: {
                    Label("پاک‌سازی کالاها", systemImage: "trash").frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
                .disabled(model.isFetching)
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var primaryActionTitle: String {
        if model.isCancelling { return "در حال توقف دریافت…" }
        if !model.isFetching { return "بررسی و دریافت اطلاعات" }
        return model.isPaused ? "ادامه دریافت اطلاعات" : "مکث دریافت اطلاعات"
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("وضعیت دریافت")
            Text(model.status).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            ProgressView(value: model.progress).tint(teal)
            HStack {
                Text("پیشرفت: \(Int(model.progress * 100))٪")
                Spacer()
                Text("صفحه‌ها: \(model.completedPages) از \(model.totalPages)")
            }
            .font(.caption).foregroundStyle(.secondary)
            Text("تعداد کالاهای ذخیره‌شده: \(model.cache.products.count)")
                .font(.caption).foregroundStyle(.secondary)
            if !model.errors.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("گزارش خطاها").font(.caption.bold()).foregroundStyle(.red)
                    ForEach(Array(model.errors.enumerated()), id: \.offset) { _, error in
                        Text("• \(error)").font(.caption).foregroundStyle(.red)
                    }
                }
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle("کالاهای تخفیف‌دار")
                Spacer()
                Text(model.visibleRangeText).font(.caption).foregroundStyle(.secondary)
            }
            TextField("جست‌وجوی نام کالا", text: $model.searchText)
                .textFieldStyle(.roundedBorder)
            Picker("مرتب‌سازی", selection: $model.sortMode) {
                ForEach(AppViewModel.SortMode.allCases) { mode in Text(mode.title).tag(mode) }
            }
            .pickerStyle(.menu)
            if model.visibleProducts.isEmpty {
                ContentUnavailableView("کالایی برای نمایش نیست", systemImage: "basket", description: Text("پس از دریافت اطلاعات، کالاهای تخفیف‌دار اینجا نمایش داده می‌شوند."))
                    .padding(.vertical, 12)
            } else {
                HStack {
                    Button("قبلی") { model.setPage(model.currentPage - 1) }
                        .disabled(model.currentPage == 0)
                    Spacer()
                    Text("صفحه \(fa(model.currentPage + 1)) از \(fa(model.totalPages))")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button("بعدی") { model.setPage(model.currentPage + 1) }
                        .disabled(model.currentPage >= model.totalPages - 1)
                }
                .buttonStyle(.bordered)
                LazyVStack(spacing: 8) {
                    ForEach(model.visibleProducts) { product in
                        Button { selectedProduct = product } label: { ProductRow(product: product) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.headline).foregroundStyle(Color.primary)
    }

    private func fa(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fa_IR")))
    }
}

private struct ProductRow: View {
    let product: Product
    private let teal = Color(red: 8/255, green: 127/255, blue: 104/255)

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top) {
                Text(product.name).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("٪\(product.discount)")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(teal, in: Capsule())
            }
            HStack {
                Text(product.source).font(.caption).foregroundStyle(.secondary)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(price(product.oldPrice) + " تومان")
                        .font(.caption).strikethrough().foregroundStyle(.secondary)
                    Text(price(product.newPrice) + " تومان")
                        .font(.subheadline.bold()).foregroundStyle(teal)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.98, green: 0.98, blue: 0.98), in: RoundedRectangle(cornerRadius: 12))
    }

    private func price(_ value: Int64) -> String {
        value.formatted(.number.locale(Locale(identifier: "fa_IR")))
    }
}

private struct ProductDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let product: Product
    private let teal = Color(red: 8/255, green: 127/255, blue: 104/255)

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(product.name).font(.title3.bold())
                detail("قیمت قبلی", price(product.oldPrice) + " تومان", crossed: true)
                detail("درصد تخفیف", "٪\(product.discount)")
                detail("قیمت فعلی", price(product.newPrice) + " تومان", emphasized: true)
                detail("فروشگاه", product.source)
                if let url = URL(string: product.productUrl), !product.productUrl.isEmpty {
                    Link("مشاهده صفحه کالا", destination: url)
                        .font(.headline)
                        .foregroundStyle(teal)
                        .padding(.top, 8)
                } else {
                    Text("پیوند صفحه کالا در دسترس نیست.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("بستن") { dismiss() } } }
            .navigationTitle("جزئیات کالا")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func detail(_ title: String, _ value: String, crossed: Bool = false, emphasized: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(emphasized ? .bold : .regular)
                .foregroundStyle(emphasized ? teal : Color.primary)
                .strikethrough(crossed)
        }
    }

    private func price(_ value: Int64) -> String {
        value.formatted(.number.locale(Locale(identifier: "fa_IR")))
    }
}
