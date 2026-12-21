# lag

macOS のユーザー LaunchAgents を直感的に操作する CLI の試作版 (v0.1.0)。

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
lag start n8n
lag stop n8n
lag restart n8n
```

完全一致を優先し、部分一致は一意の場合のみ許可します。複数候補がある場合は操作せずエラーにします。

| Command | Behavior |
|---|---|
| list | 手元の plist を検索し、登録状況を表示（loaded は実行中とは限らない） |
| status | launchctl print の詳細 |
| start | 未登録なら bootstrap、その後 kickstart |
| stop | bootout による登録解除。KeepAlive のサービスも停止 |
| restart | 登録済みなら kickstart -k、未登録なら start と同じ |

stop は plist を削除せず永続的な disable もしません。次回ログインで再登録されることがあります。
既に disable されているエージェントを自動で有効化しません。
start/restart の成功は launchctl が要求を受け付けたことを示し、稼働継続を保証するものではありません。
GUI セッションが存在する macOS 上で使ってください。

## Limitations

- システム LaunchDaemons、他ユーザー、管理者権限、plist の作成・変更は対象外。
- ログ、永続的な enable/disable、Homebrew 管理状態との整合は今後の検討。
- 作成環境は Linux で Swift 未インストールのため、コンパイル・テスト・macOS 実機動作は未確認。まず無害な試験用エージェントで確認してください。
- launchctl の未登録サービスの終了コード 113 に依存します。Mac 実機で確認が必要です。その他のエラーは未登録扱いせず中断します。

## Reference

- `man launchctl` (macOS)
- https://kip.land/references/launchd
