# نگاشت سورس اندروید به نسخه آیفون

| سورس اندروید | فایل نسخه آیفون | توضیح |
|---|---|---|
| `MainActivity.kt` | `ContentView.swift` و `AppViewModel.swift` | صفحه اصلی، کنترل دریافت، جست‌وجو و نمایش کالا |
| `ProductNameResolver.kt` | `StoreText.productName` در `JSONStoreAdapters.swift` | استخراج نام کالا از پاسخ‌های چندلایه |
| `FetchControl.kt` | `FetchControl.swift` | مکث، ادامه و لغو |
| `StoreRepository.kt` | `StoreFetching.swift` | قرارداد اتصال و دریافت شبکه |
| `OfoghAdapter.kt` | `OfoghStoreAdapter` در `HTMLStoreAdapters.swift` | خواندن صفحه‌های HTML افق کوروش |
| `OkalaAdapter.kt` | `OkalaStoreAdapter` در `JSONStoreAdapters.swift` | مکان‌یابی، انتخاب فروشگاه نزدیک و دریافت دسته‌ها |
| `ShahrvandAdapter.kt` | `ShahrvandStoreAdapter` در `HTMLStoreAdapters.swift` | صفحه‌بندی و خواندن کالاهای شهروند |
| `EtkaAdapter.kt` | `EtkaStoreAdapter` در `JSONStoreAdapters.swift` | خواندن فهرست و صفحه‌های اتکا |
| `LocalCache` در `MainActivity.kt` | `LocalCache.swift` | ذخیره کالاها و محدوده اکالا روی دستگاه |

## تفاوت‌ها و موارد منتقل‌نشده

- نمایش کالاها در نسخه آیفون با صفحه‌بندی ۵۰تایی و جزئیات کالا پیاده شده است.
- اطلاعیه‌های رفاه در سورس اندروید نیز غیرفعال هستند؛ این نسخه آن‌ها را فعال نمی‌کند.
- رفتار شبکه فروشگاه‌ها باید روی دستگاه واقعی آزمایش شود؛ نگاشت کد به‌تنهایی به معنی سازگاری زنده نیست.
