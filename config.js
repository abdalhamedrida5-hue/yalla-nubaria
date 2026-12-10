// إعدادات التطبيق - Supabase
window.APP_CONFIG = {
  SUPABASE_URL: "https://wvsyvonvlkexwziyejog.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_yMsHFXYtTvz2K72dWiLY2A_mpuMlpQv",
  // العمولة اتلغت (قرار المالك ١٠ ديسمبر ٢٠٢٦): اشتراك شهري بس
  COMMISSION_RATE: 0,
  ADMIN_PAY_PHONE: "01061777039",
  SUPPORT_PHONE: "01061777039",
  // الشحن والسحب بالمحفظة متوقفين مؤقتاً (مراجعة ترخيص). رجّعها true لما نوافق.
  WALLET_TRANSFER_ENABLED: false,
  WALLET_PROVIDER_ENABLED: false,
  // الدفع الأساسي دلوقتي: كاش عند الاستلام
  CASH_ON_DELIVERY: true,
  // الاشتراك الشهري للمحل والكابتن (الزبون مجاني). التحصيل يدوي دلوقتي.
  SUBSCRIPTION_PRICE: 100,
  SUBSCRIPTION_DAYS: 30,
  // لما نضيف بوابة دفع: خليها true واربط paySubscription في app.js
  PAYMENTS_ENABLED: false,
  APP_NAME: "يلا نوبارية"
};
