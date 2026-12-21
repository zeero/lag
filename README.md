# lag

macOS のユーザー LaunchAgents を直感的に操作する CLI の試作版 (v0.2.0)。

対象は `~/Library/LaunchAgents/*.plist` と現在のユーザーの GUI セッションのみ。

## Build

macOS 13 以降、Swift 5.9 以降、Xcode Command Line Tools が必要です。
Swift Argument Parser の初回取得にはインターネット接続が必要です。

```sh
swift build -c release
swift test
.build/release/lag --help
mkdir -p ~/.local/bin
install -m 755 .build/release/lag ~/.local/bin/lag
```

`~/.local/bin` を PATH に追加してください。

## Usage

```sh
lag list
lag status n8n
lag status n8n --raw
lag start n8n
lag stop n8n
lag restart n8n
```

完全一致を優先し、部分一致は一意の場合のみ許可します。複数候補がある場合は操作せずエラーにします。

| Command | Behavior |
|---|---|
| list | 手元の plist を検索し、登録状況を表示（loaded は実行中とは限らない） |
| status | 稼働状態、PID、実行回数、終了コード、plist とログのパスを要約（`--raw` で従来の詳細表示） |
| start | 未登録なら bootstrap、その後 kickstart |
| stop | bootout による登録解除。KeepAlive のサービスも停止 |
| restart | 登録済みなら kickstart -k、未登録なら start と同じ |

### Status

通常表示の例（値は例示です）。

```text
● Running  com.example.n8n
  Registration Loaded
  PID          1234
  Runs         3
  Last exit    0
  Program      /opt/homebrew/bin/n8n
  Plist        /Users/example/Library/LaunchAgents/com.example.n8n.plist
  Stdout       /tmp/n8n.log
  Stderr       /tmp/n8n.error.log
```

登録済みでも待機中の場合は `Waiting` と表示します。未登録は `Unloaded`、状態を取得できない場合は `Unknown` と表示します。未設定のログパスは省略します。端末でのみ色を使用し、`NO_COLOR` でも色を無効化できます。詳細調査には `lag status n8n --raw` を使用してください。

launchctl の人間向け出力を解析しているため、macOS によって形式が変わる可能性があります。

stop は plist を削除せず永続的な disable もしません。次回ログインで再登録されることがあります。
既に disable されているエージェントを自動で有効化しません。
start/restart の成功は launchctl が要求を受け付けたことを示し、稼働継続を保証するものではありません。
GUI セッションが存在する macOS 上で使ってください。

## Limitations

- システム LaunchDaemons、他ユーザー、管理者権限、plist の作成・変更は対象外。
- ログ、永続的な enable/disable、Homebrew 管理状態との整合は今後の検討。
- GitHub Actions で macOS のビルド・ユニットテストを実行しますが、実機の LaunchAgents の操作は未確認。まず無害な試験用エージェントで確認してください。
- launchctl の未登録サービスの終了コード 113 に依存します。Mac 実機で確認が必要です。その他のエラーは未登録扱いせず中断します。

## Release (maintainers)

`main` でバージョンを更新し、コミットメッセージを `Release vX.Y.Z` として push すると、テストとビルド成功後に対応するタグ・GitHub Release が作成されます。従来のタグ push と Actions の手動実行にも対応します。タグとバイナリのバージョンが一致しない場合は公開しません。

## Reference

- `man launchctl` (macOS)
- https://kip.land/references/launchd
