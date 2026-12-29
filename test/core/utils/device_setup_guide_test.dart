import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/core/utils/device_setup_guide.dart';

void main() {
  test('detectDeviceBrandFamily maps major Android OEMs accurately', () {
    expect(
      detectDeviceBrandFamily(manufacturer: 'samsung', brand: 'Samsung'),
      DeviceBrandFamily.samsung,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'Xiaomi', brand: 'Redmi'),
      DeviceBrandFamily.xiaomi,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'OnePlus', brand: 'OnePlus'),
      DeviceBrandFamily.oppoOnePlusRealme,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'OPPO', brand: 'realme'),
      DeviceBrandFamily.oppoOnePlusRealme,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'vivo', brand: 'iQOO'),
      DeviceBrandFamily.vivo,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'HUAWEI', brand: 'HONOR'),
      DeviceBrandFamily.huaweiHonor,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'INFINIX', brand: 'Tecno'),
      DeviceBrandFamily.infinixTecno,
    );
    expect(
      detectDeviceBrandFamily(manufacturer: 'Google', brand: 'google'),
      DeviceBrandFamily.generic,
    );
  });

  test('hasLikelyBuiltInDialerRecorder returns true for OEMs and false for generic',
      () {
    expect(hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.samsung), isTrue);
    expect(hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.xiaomi), isTrue);
    expect(
      hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.oppoOnePlusRealme),
      isTrue,
    );
    expect(hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.vivo), isTrue);
    expect(
      hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.huaweiHonor),
      isTrue,
    );
    expect(
      hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.infinixTecno),
      isTrue,
    );
    expect(hasLikelyBuiltInDialerRecorder(DeviceBrandFamily.generic), isFalse);
  });
}
