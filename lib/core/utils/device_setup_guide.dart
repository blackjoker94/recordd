enum DeviceBrandFamily {
  samsung,
  xiaomi,
  oppoOnePlusRealme,
  vivo,
  huaweiHonor,
  infinixTecno,
  generic,
}

DeviceBrandFamily detectDeviceBrandFamily({
  required String manufacturer,
  required String brand,
}) {
  final id = '$manufacturer $brand'.toLowerCase();
  if (id.contains('samsung')) return DeviceBrandFamily.samsung;
  if (id.contains('xiaomi') || id.contains('redmi') || id.contains('poco')) {
    return DeviceBrandFamily.xiaomi;
  }
  if (id.contains('oneplus') || id.contains('oppo') || id.contains('realme')) {
    return DeviceBrandFamily.oppoOnePlusRealme;
  }
  if (id.contains('vivo') || id.contains('iqoo')) {
    return DeviceBrandFamily.vivo;
  }
  if (id.contains('huawei') || id.contains('honor')) {
    return DeviceBrandFamily.huaweiHonor;
  }
  if (id.contains('infinix') || id.contains('tecno') || id.contains('itel')) {
    return DeviceBrandFamily.infinixTecno;
  }
  return DeviceBrandFamily.generic;
}

bool hasLikelyBuiltInDialerRecorder(DeviceBrandFamily brand) {
  return switch (brand) {
    DeviceBrandFamily.samsung ||
    DeviceBrandFamily.xiaomi ||
    DeviceBrandFamily.oppoOnePlusRealme ||
    DeviceBrandFamily.vivo ||
    DeviceBrandFamily.huaweiHonor ||
    DeviceBrandFamily.infinixTecno =>
      true,
    DeviceBrandFamily.generic => false,
  };
}
