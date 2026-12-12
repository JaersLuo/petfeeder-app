// 凭据持久化单元测试：五字段读写/清除/缺字段判空（shared_preferences mock）。
import 'package:flutter_test/flutter_test.dart';
import 'package:petfeeder_app/credentials.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('默认预填值与固件/服务器一致（TCP 1883）', () {
    const c = Credentials.defaults;
    expect(c.host, '47.106.109.169');
    expect(c.port, 1883);
    expect(c.user, 'petfeeder');
    expect(c.deviceId, 'feeder01');
    expect(c.pass.isNotEmpty, true);
  });

  test('从未登录时 load 返回 null', () async {
    final store = CredentialStore();
    expect(await store.load(), isNull);
  });

  test('save 后 load 五字段完整往返', () async {
    final store = CredentialStore();
    const c = Credentials(
        host: '1.2.3.4', port: 1884, user: 'u', pass: 'p@ss', deviceId: 'f02');
    await store.save(c);
    final got = await store.load();
    expect(got, isNotNull);
    expect(got!.host, '1.2.3.4');
    expect(got.port, 1884);
    expect(got.user, 'u');
    expect(got.pass, 'p@ss');
    expect(got.deviceId, 'f02');
  });

  test('clear 后 load 返回 null（清除凭据）', () async {
    final store = CredentialStore();
    await store.save(Credentials.defaults);
    await store.clear();
    expect(await store.load(), isNull);
  });

  test('缺任一字段视为未登录（不半套凭据自动连接）', () async {
    SharedPreferences.setMockInitialValues({
      'pf_host': '47.106.109.169',
      'pf_port': 1883,
      'pf_user': 'petfeeder',
      // 缺 pf_pass / pf_device
    });
    expect(await CredentialStore().load(), isNull);
  });
}