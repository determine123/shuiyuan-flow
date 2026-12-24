"""校验交付 APK 的 ABI 声明与 Flutter 引擎，防止插件额外带入不支持的架构。

项目 abiFilters 允许 arm64-v8a 与 x86_64；其中 Flutter 引擎（libflutter.so 与
release 的 libapp.so）只会出现在 --target-platform 指定的架构上，其余 ABI 目录
可能只是某个 JNI 插件自带的 native 库，不应据此要求每个 ABI 都有引擎。

校验项：
  1. lib/ 下出现的 ABI 必须在允许白名单内（默认 arm64-v8a,x86_64）
  2. 至少存在一个含 libflutter.so 的架构，且引擎架构在白名单内
  3. release 模式下 libapp.so 与 libflutter.so 必须在同一组架构上
  4. debug 模式下必须含 assets/flutter_assets/kernel_blob.bin
可用 --mode / --abis / --engine-abis 显式覆盖，供 CI 固定口径。
"""
import argparse
import json
import zipfile

parser = argparse.ArgumentParser()
parser.add_argument('apk')
parser.add_argument('--mode', choices=('debug', 'release'))
parser.add_argument('--abis', help='允许的 ABI 白名单，逗号分隔，默认 arm64-v8a,x86_64')
parser.add_argument('--engine-abis', help='要求 Flutter 引擎精确落在这些 ABI 上，逗号分隔')
args = parser.parse_args()

with zipfile.ZipFile(args.apk) as apk:
    names = set(apk.namelist())
    abis = {name.split('/')[1] for name in names if name.startswith('lib/')}
    allowed = set(args.abis.split(',')) if args.abis else {'arm64-v8a', 'x86_64'}
    has_kernel = 'assets/flutter_assets/kernel_blob.bin' in names
    mode = args.mode or ('debug' if has_kernel else 'release')

    unexpected = abis - allowed
    assert not unexpected, f'存在非交付架构：{sorted(unexpected)}，允许 {sorted(allowed)}'
    assert abis, 'APK 中没有任何 native 库目录'

    flutter_abis = {
        name.split('/')[1] for name in names
        if name.startswith('lib/') and name.endswith('/libflutter.so')
    }
    assert flutter_abis, 'APK 中没有找到任何 libflutter.so'
    assert flutter_abis <= allowed, f'Flutter 引擎架构超出白名单：{sorted(flutter_abis)}'
    if args.engine_abis:
        required = set(args.engine_abis.split(','))
        assert flutter_abis == required, f'Flutter 引擎架构为 {sorted(flutter_abis)}，期望 {sorted(required)}'

    if mode == 'debug':
        assert has_kernel, '缺少 Debug Dart 程序'
    else:
        app_abis = {
            name.split('/')[1] for name in names
            if name.startswith('lib/') and name.endswith('/libapp.so')
        }
        assert app_abis == flutter_abis, f'libapp.so 架构 {sorted(app_abis)} 与引擎 {sorted(flutter_abis)} 不一致'

    print(json.dumps({
        'result': 'PASS',
        'mode': mode,
        'allowed_abis': sorted(allowed),
        'present_abis': sorted(abis),
        'flutter_engine_abis': sorted(flutter_abis),
        'plugin_only_abis': sorted(abis - flutter_abis),
    }, indent=2))
