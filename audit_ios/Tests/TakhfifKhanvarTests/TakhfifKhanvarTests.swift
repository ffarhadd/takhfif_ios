import XCTest
@testable import TakhfifKhanvar

final class TakhfifKhanvarTests: XCTestCase {
    func testPersianAndArabicDigitsAreParsed() {
        XCTAssertEqual(StoreText.number("۱۲۳٬۴۵۶"), 123456)
        XCTAssertEqual(StoreText.number("١٢٣,٤٥٦"), 123456)
    }

    func testValidDiscountProductIsAccepted() {
        let product = Product(
            name: "روغن مایع",
            oldPrice: 120_000,
            newPrice: 96_000,
            discount: 20,
            source: "آزمایشی"
        )
        XCTAssertTrue(product.isValidDiscount)
    }

    func testInvalidDiscountProductIsRejected() {
        let product = Product(
            name: "روغن مایع",
            oldPrice: 90_000,
            newPrice: 100_000,
            discount: 10,
            source: "آزمایشی"
        )
        XCTAssertFalse(product.isValidDiscount)
    }

    func testUnavailableProductNameIsRejected() {
        XCTAssertFalse(StoreText.isUsableName("ناموجود"))
        XCTAssertTrue(StoreText.isUsableName("روغن مایع"))
    }
}
