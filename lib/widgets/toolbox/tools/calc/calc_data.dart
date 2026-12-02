import 'package:flutter/material.dart';

/// داده‌ی واحدها و ثابت‌های فیزیکی (CODATA 2018) برای ماشین‌حساب مهندسی.

class UnitDef {
  const UnitDef(this.name, this.symbol, this.factor);

  final String name;
  final String symbol;

  /// ضریب تبدیل به واحد پایه‌ی همان دسته
  final double factor;
}

class UnitCat {
  const UnitCat(this.name, this.icon, this.units, {this.temp = false});

  final String name;
  final IconData icon;
  final List<UnitDef> units;

  /// دما با ضریب ساده تبدیل نمی‌شود
  final bool temp;
}

double _toKelvin(String s, double v) {
  switch (s) {
    case 'C':
      return v + 273.15;
    case 'F':
      return (v - 32) * 5 / 9 + 273.15;
    case 'R':
      return v * 5 / 9;
  }
  return v;
}

double _fromKelvin(String s, double k) {
  switch (s) {
    case 'C':
      return k - 273.15;
    case 'F':
      return (k - 273.15) * 9 / 5 + 32;
    case 'R':
      return k * 9 / 5;
  }
  return k;
}

double convertUnits(UnitCat c, int from, int to, double v) {
  final a = c.units[from];
  final b = c.units[to];
  if (c.temp) return _fromKelvin(b.symbol, _toKelvin(a.symbol, v));
  return v * a.factor / b.factor;
}

const List<UnitCat> kUnitCats = <UnitCat>[
  UnitCat('طول', Icons.straighten, <UnitDef>[
    UnitDef('میکرون', 'µm', 1e-6),
    UnitDef('میلی‌متر', 'mm', 0.001),
    UnitDef('سانتی‌متر', 'cm', 0.01),
    UnitDef('متر', 'm', 1.0),
    UnitDef('کیلومتر', 'km', 1000.0),
    UnitDef('فرسنگ (۶ کیلومتر)', 'farsang', 6000.0),
    UnitDef('اینچ', 'in', 0.0254),
    UnitDef('فوت', 'ft', 0.3048),
    UnitDef('یارد', 'yd', 0.9144),
    UnitDef('مایل', 'mi', 1609.344),
    UnitDef('مایل دریایی', 'nmi', 1852.0),
    UnitDef('آنگستروم', 'Å', 1e-10),
    UnitDef('سال نوری', 'ly', 9.4607304725808e15),
  ]),
  UnitCat('جرم', Icons.scale, <UnitDef>[
    UnitDef('میلی‌گرم', 'mg', 1e-6),
    UnitDef('قیراط', 'ct', 2e-4),
    UnitDef('گرم', 'g', 0.001),
    UnitDef('کیلوگرم', 'kg', 1.0),
    UnitDef('تن', 't', 1000.0),
    UnitDef('اونس', 'oz', 0.028349523125),
    UnitDef('پوند', 'lb', 0.45359237),
    UnitDef('استون', 'st', 6.35029318),
  ]),
  UnitCat('دما', Icons.thermostat, <UnitDef>[
    UnitDef('سانتی‌گراد', 'C', 1.0),
    UnitDef('فارنهایت', 'F', 1.0),
    UnitDef('کلوین', 'K', 1.0),
    UnitDef('رانکین', 'R', 1.0),
  ], temp: true),
  UnitCat('زمان', Icons.schedule, <UnitDef>[
    UnitDef('میلی‌ثانیه', 'ms', 0.001),
    UnitDef('ثانیه', 's', 1.0),
    UnitDef('دقیقه', 'min', 60.0),
    UnitDef('ساعت', 'h', 3600.0),
    UnitDef('روز', 'd', 86400.0),
    UnitDef('هفته', 'wk', 604800.0),
    UnitDef('سال (۳۶۵٫۲۵ روز)', 'yr', 31557600.0),
  ]),
  UnitCat('سرعت', Icons.speed, <UnitDef>[
    UnitDef('متر بر ثانیه', 'm/s', 1.0),
    UnitDef('کیلومتر بر ساعت', 'km/h', 1 / 3.6),
    UnitDef('مایل بر ساعت', 'mph', 0.44704),
    UnitDef('گره دریایی', 'kn', 1852 / 3600),
    UnitDef('فوت بر ثانیه', 'ft/s', 0.3048),
    UnitDef('ماخ (سطح دریا)', 'Mach', 340.29),
    UnitDef('سرعت نور', 'c', 299792458.0),
  ]),
  UnitCat('مساحت', Icons.crop_square, <UnitDef>[
    UnitDef('میلی‌متر مربع', 'mm²', 1e-6),
    UnitDef('سانتی‌متر مربع', 'cm²', 1e-4),
    UnitDef('متر مربع', 'm²', 1.0),
    UnitDef('هکتار', 'ha', 10000.0),
    UnitDef('کیلومتر مربع', 'km²', 1e6),
    UnitDef('اینچ مربع', 'in²', 6.4516e-4),
    UnitDef('فوت مربع', 'ft²', 0.09290304),
    UnitDef('جریب (اکر)', 'acre', 4046.8564224),
    UnitDef('مایل مربع', 'mi²', 2589988.110336),
  ]),
  UnitCat('حجم', Icons.local_drink, <UnitDef>[
    UnitDef('میلی‌لیتر', 'mL', 1e-6),
    UnitDef('لیتر', 'L', 1e-3),
    UnitDef('متر مکعب', 'm³', 1.0),
    UnitDef('اینچ مکعب', 'in³', 1.6387064e-5),
    UnitDef('فوت مکعب', 'ft³', 0.028316846592),
    UnitDef('گالن آمریکا', 'gal', 0.003785411784),
    UnitDef('گالن انگلیس', 'gal UK', 0.00454609),
    UnitDef('فنجان آمریکا', 'cup', 2.365882365e-4),
    UnitDef('بشکه نفت', 'bbl', 0.158987294928),
  ]),
  UnitCat('فشار', Icons.compress, <UnitDef>[
    UnitDef('پاسکال', 'Pa', 1.0),
    UnitDef('کیلوپاسکال', 'kPa', 1000.0),
    UnitDef('مگاپاسکال', 'MPa', 1e6),
    UnitDef('بار', 'bar', 1e5),
    UnitDef('میلی‌بار', 'mbar', 100.0),
    UnitDef('اتمسفر', 'atm', 101325.0),
    UnitDef('میلی‌متر جیوه', 'mmHg', 133.322387415),
    UnitDef('پوند بر اینچ مربع', 'psi', 6894.757293168),
    UnitDef('کیلوگرم‌نیرو بر سانتی‌متر مربع', 'kgf/cm²', 98066.5),
  ]),
  UnitCat('انرژی', Icons.bolt, <UnitDef>[
    UnitDef('ژول', 'J', 1.0),
    UnitDef('کیلوژول', 'kJ', 1000.0),
    UnitDef('کالری', 'cal', 4.184),
    UnitDef('کیلوکالری', 'kcal', 4184.0),
    UnitDef('وات‌ساعت', 'Wh', 3600.0),
    UnitDef('کیلووات‌ساعت', 'kWh', 3.6e6),
    UnitDef('الکترون‌ولت', 'eV', 1.602176634e-19),
    UnitDef('BTU', 'BTU', 1055.05585262),
    UnitDef('فوت‌پوند‌نیرو', 'ft·lbf', 1.3558179483314),
  ]),
  UnitCat('توان', Icons.power, <UnitDef>[
    UnitDef('وات', 'W', 1.0),
    UnitDef('کیلووات', 'kW', 1000.0),
    UnitDef('مگاوات', 'MW', 1e6),
    UnitDef('اسب‌بخار (مکانیکی)', 'hp', 745.69987158227),
    UnitDef('اسب‌بخار (متریک)', 'PS', 735.49875),
    UnitDef('BTU بر ساعت', 'BTU/h', 0.29307107017),
  ]),
  UnitCat('نیرو', Icons.north_east, <UnitDef>[
    UnitDef('نیوتن', 'N', 1.0),
    UnitDef('کیلونیوتن', 'kN', 1000.0),
    UnitDef('کیلوگرم‌نیرو', 'kgf', 9.80665),
    UnitDef('پوند‌نیرو', 'lbf', 4.4482216152605),
    UnitDef('دین', 'dyn', 1e-5),
  ]),
  UnitCat('زاویه', Icons.architecture, <UnitDef>[
    UnitDef('درجه', '°', 1.0),
    UnitDef('رادیان', 'rad', 57.29577951308232),
    UnitDef('گراد', 'grad', 0.9),
    UnitDef('دور', 'rev', 360.0),
    UnitDef('دقیقه‌ی قوسی', '′', 1 / 60),
    UnitDef('ثانیه‌ی قوسی', '″', 1 / 3600),
  ]),
  UnitCat('داده', Icons.sd_storage, <UnitDef>[
    UnitDef('بیت', 'bit', 0.125),
    UnitDef('بایت', 'B', 1.0),
    UnitDef('کیلوبایت', 'KB', 1e3),
    UnitDef('مگابایت', 'MB', 1e6),
    UnitDef('گیگابایت', 'GB', 1e9),
    UnitDef('ترابایت', 'TB', 1e12),
    UnitDef('کیبی‌بایت', 'KiB', 1024.0),
    UnitDef('مبی‌بایت', 'MiB', 1048576.0),
    UnitDef('گیبی‌بایت', 'GiB', 1073741824.0),
  ]),
];

class PhysConst {
  const PhysConst(this.name, this.symbol, this.value, this.unit);

  final String name;
  final String symbol;
  final double value;
  final String unit;
}

const List<PhysConst> kConstants = <PhysConst>[
  PhysConst('سرعت نور در خلأ', 'c', 299792458.0, 'm/s'),
  PhysConst('ثابت پلانک', 'h', 6.62607015e-34, 'J·s'),
  PhysConst('ثابت پلانک کاهش‌یافته', 'ħ', 1.054571817e-34, 'J·s'),
  PhysConst('بار الکتریکی بنیادی', 'e', 1.602176634e-19, 'C'),
  PhysConst('ثابت بولتزمن', 'k_B', 1.380649e-23, 'J/K'),
  PhysConst('عدد آووگادرو', 'N_A', 6.02214076e23, '1/mol'),
  PhysConst('ثابت جهانی گازها', 'R', 8.314462618, 'J/(mol·K)'),
  PhysConst('ثابت گرانش', 'G', 6.6743e-11, 'm³/(kg·s²)'),
  PhysConst('شتاب گرانش استاندارد', 'g', 9.80665, 'm/s²'),
  PhysConst('گذردهی خلأ', 'ε₀', 8.8541878128e-12, 'F/m'),
  PhysConst('تراوایی خلأ', 'μ₀', 1.25663706212e-6, 'N/A²'),
  PhysConst('ثابت کولن', 'k_e', 8.9875517923e9, 'N·m²/C²'),
  PhysConst('جرم الکترون', 'm_e', 9.1093837015e-31, 'kg'),
  PhysConst('جرم پروتون', 'm_p', 1.67262192369e-27, 'kg'),
  PhysConst('جرم نوترون', 'm_n', 1.67492749804e-27, 'kg'),
  PhysConst('واحد جرم اتمی', 'u', 1.66053906660e-27, 'kg'),
  PhysConst('ثابت فارادی', 'F', 96485.33212, 'C/mol'),
  PhysConst('ثابت ساختار ریز', 'α', 7.2973525693e-3, '—'),
  PhysConst('ثابت ریدبرگ', 'R_∞', 10973731.568160, '1/m'),
  PhysConst('شعاع بور', 'a₀', 5.29177210903e-11, 'm'),
  PhysConst('مگنتون بور', 'μ_B', 9.2740100783e-24, 'J/T'),
  PhysConst('ثابت استفان–بولتزمن', 'σ', 5.670374419e-8, 'W/(m²·K⁴)'),
  PhysConst('ثابت جابه‌جایی وین', 'b', 2.897771955e-3, 'm·K'),
  PhysConst('حجم مولی گاز ایده‌آل (۰°C و ۱ atm)', 'V_m', 0.022413969545, 'm³/mol'),
  PhysConst('فشار اتمسفر استاندارد', 'atm', 101325.0, 'Pa'),
  PhysConst('دمای صفر مطلق', '0 K', -273.15, '°C'),
  PhysConst('سرعت صوت در هوا (۲۰°C)', 'v_s', 343.0, 'm/s'),
  PhysConst('شعاع متوسط زمین', 'R_⊕', 6.371e6, 'm'),
  PhysConst('جرم زمین', 'M_⊕', 5.9722e24, 'kg'),
  PhysConst('جرم خورشید', 'M_☉', 1.98847e30, 'kg'),
  PhysConst('واحد نجومی', 'AU', 1.495978707e11, 'm'),
  PhysConst('سال نوری', 'ly', 9.4607304725808e15, 'm'),
  PhysConst('پارسک', 'pc', 3.0856775814914e16, 'm'),
  PhysConst('عدد پی', 'π', 3.141592653589793, '—'),
  PhysConst('عدد نپر', 'e', 2.718281828459045, '—'),
  PhysConst('نسبت طلایی', 'φ', 1.618033988749895, '—'),
  PhysConst('ثابت اویلر–ماسکرونی', 'γ', 0.5772156649015329, '—'),
  PhysConst('جذر ۲', '√2', 1.4142135623730951, '—'),
];
