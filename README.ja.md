<p align="center">
  <img src="docs/app-icon.png" alt="CarCanvas" width="128" height="128" />
</p>

<h1 align="center">CarCanvas</h1>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh.md">简体中文</a> ·
  <strong>日本語</strong>
</p>

自分の写真で CarPlay の壁紙を置き換え、元のキャッシュをバックアップ・復元できます。[hotd0g](https://github.com/lostfnm/hotd0g) を使用しています。

## 動作要件

- iOS **16.0–27.3 RC**。それ以降のバージョンもブロックされません。

## インストール

署名されていない IPA は、ご自身の Apple ID で署名する必要があります。ソースを使うのが一番簡単で、一度入れればその後も同じ場所から更新できます：

```
https://linkpass888.github.io/Sideload/source.json
```

[AltStore](https://altstore.io/)、SideStore、Feather のいずれかにこのソースを追加すると、そこからインストールと更新ができます。[サイドロード用ページ](https://linkpass888.github.io/Sideload/) を開いてボタンを押しても追加できます。ソースには Kazumi と AirBeep も含まれます。

または [Releases](https://github.com/LinkPass888/CarCanvas/releases/latest) から `CarCanvas-v*-unsigned.ipa` をダウンロードし、署名してインストールしてください。

## 5 ステップで使う

1. CarPlay の **設定 → 壁紙** で模様付き壁紙を順に切り替え、キャッシュをダウンロードします。壁紙が表示されない場合はまずここから。

   ![CarPlay の壁紙選択画面](docs/carplay-wallpaper-picker.png)

2. **壁紙**タブを開きます。キャッシュされた壁紙はファイル名順（Light が Dark の前）に2列表示されます。ロックしない場合、キャッシュできるのは6つまでです。**ロック**でシステムの削除を防げ、1つロックするごとにもう1つ多く、最大12個すべて保存できます。上部にロック済み／未ロック数と、すべてロック／すべて解除があります。
3. 壁紙の下の **置き換え** から写真を選びます。切り抜きはピンチズーム（1–5倍）、ダブルタップでリセット。ファイルごとに変更してアプリ内に一時保存し、プレビュー左下の **×** はその1枚の保留中変更だけを取り消します。
4. **適用**をタップして保留中の変更を書き込みます。適用後は自動でリスプリングして再読み込みします。
5. CarPlay に再接続して壁紙を確認します。

## 既知の制限

- **キャッシュは最大12個、未ロックは最大6個。** ロックしない場合、キャッシュできる壁紙ファイルは6つまでです。1つロックするごとにもう1つ多く、最大12個すべて保存できます。ロック解除できるのは最大6つまでで、それ以上はシステムに削除されます。
- **署名 Bundle ID（blobswap）。** 証明書に単一の明示的 App ID しかない場合や、他の hotd0g ツールと共存して接続に失敗する場合は、[YangJiiii/blobswap](https://github.com/YangJiiii/blobswap)（hotd0g 有効化ヘルパー）で一度有効化し、「設定 → サンドボックス Token（blobswap）」に Token を貼り付けてください。以降は任意の Bundle ID で動作します。

## バックアップとメンテナンス

- 新しく見つかったキャッシュは最初に読み取ったときだけバックアップされ、上書きされません。壁紙が削除されてもバックアップは残ります。バックアップは下部の**バックアップ**タブにあり、長押しでプレビューと個別復元、または一括復元ができます。復元は一時保存されるので、壁紙タブに戻って**適用**してください。
- **設定**のキャッシュ削除は、壁紙キャッシュ、全バックアップと変更状態を完全に削除し、すぐにリスプリングするか後でにするか選べます。初回設定には不要なメンテナンス操作です。

## ビルド

Xcode 26 と XcodeGen、または GitHub Actions を使用します。リポジトリにはソースのみを保存し、IPA は CI で生成します。

```sh
brew install xcodegen
xcodegen generate
bash scripts/build-unsigned-ipa.sh
```

## ライセンスと謝辞

[GPL-3.0-or-later](LICENSE) · [コンポーネントのライセンス](THIRD_PARTY_LICENSES/README.md)

[hotd0g](https://github.com/lostfnm/hotd0g)、[blobswap](https://github.com/YangJiiii/blobswap)、[オリジナルの CarCanvas](https://github.com/Dcsyhi1998/CarCanvas) に感謝します。

[Telegram](https://t.me/linkpass666) · [Afdian](https://afdian.com/a/linkpass)

自分のデバイスでのみ使用し、操作前にバックアップしてください。Apple の公式製品ではありません。
