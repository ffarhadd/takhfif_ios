import Foundation

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
    print("PASS: \(message)")
}

@main
struct CoreSmokeTests {
    static func main() {
        expect(StoreText.digits("۱۲۳۴۵۶") == "123456", "تبدیل رقم‌های فارسی")
        expect(StoreText.digits("١٢٣٤٥٦") == "123456", "تبدیل رقم‌های عربی")
        expect(StoreText.number("۱۲۳٬۴۵۶") == 123456, "خواندن قیمت با جداکننده فارسی")
        expect(StoreText.number("١٢٣,٤٥٦") == 123456, "خواندن قیمت با جداکننده انگلیسی")
        expect(StoreText.number("نامشخص") == nil, "رد قیمت نامعتبر")
        expect(StoreText.number(NSNull()) == nil, "رد مقدار تهی")
        expect(StoreText.isUsableName("روغن مایع"), "پذیرش نام کالای معتبر")
        expect(!StoreText.isUsableName("ناموجود"), "رد نام کالای ناموجود")
        expect(!StoreText.isUsableName("کالای ناموجود"), "رد نامی که عبارت ناموجود دارد")

        let nested: [String: Any] = ["product": ["name": "روغن مایع"]]
        expect(StoreText.productName(nested) == "روغن مایع", "استخراج نام از ساختار تو در تو")

        let good = Product(name: "روغن مایع", oldPrice: 120_000, newPrice: 96_000, discount: 20, source: "آزمایشی")
        let badPrice = Product(name: "روغن مایع", oldPrice: 90_000, newPrice: 100_000, discount: 10, source: "آزمایشی")
        let badPercent = Product(name: "روغن مایع", oldPrice: 120_000, newPrice: 96_000, discount: 100, source: "آزمایشی")
        expect(good.isValidDiscount, "پذیرش تخفیف معتبر")
        expect(!badPrice.isValidDiscount, "رد قیمت جدید بالاتر از قیمت قبلی")
        expect(!badPercent.isValidDiscount, "رد درصد تخفیف خارج از بازه")
        expect(good.id == good.id, "شناسه پایدار کالا")
        expect(StoreOption.all.map(\.id) == ["ofogh", "okala", "shahrvand", "etka"], "وجود چهار فروشگاه موردنظر")
        print("ALL CORE SMOKE TESTS PASSED")
    }
}
