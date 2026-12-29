# Touch Bar pulse最终版

[中文主页](../README.md) · [Playback and permissions](PLAYBACK.md) · [Credits](../THIRD_PARTY_NOTICES.md)

Edit an MTMR layout on a MacBook Pro with a Touch Bar. Drag apps into place, remap the screenshot key, and try the layout on the physical strip before saving. The editor is in Chinese.

![TouchBar Pulse layout editor](layout.png)

## Final version

Synced lyrics show the title and artist during the intro and keep the current line highlighted when paused. Optional NetEase matching sends the title and artist to LRCLIB if local timed lyrics are missing. The extensions panel includes HapticKey and three games. Public builds use system symbols without the original game images or audio.

## Build and run

From a source checkout, run `bash install.sh --install` and then `bash install.sh --verify`. The installer reuses MTMR if present and leaves your layout untouched. See [AI installation instructions](../AI_INSTALL.md) for the full workflow. Lyrics do not require screen recording.

Use macOS 13 or later and Apple Command Line Tools. Install and start [MTMR](https://github.com/Toxblh/MTMR/releases) first. Download the source ZIP from GitHub, extract it and run these commands at the repository root.

```bash
bash Pulse/build.sh
open "Touch Bar pulse最终版.app"
```

The build uses local ad hoc signing. Back up `~/Library/Application Support/MTMR/items.json` before editing. Pulse replaces the entire configuration on save. It cannot merge custom scripts.

| Control | Action |
| --- | --- |
| 快捷应用 | Add, reorder or group apps. |
| 布局编辑 | Move keys and adjust spacing. |
| 性能监控 | Select system monitors and choose English or Chinese labels. |
| 组件库 | Add tools such as a timer, clock or labeled sliders. |
| 实体实时预览 | Temporarily update the physical strip. Turn off to restore. |
| 应用更改 | Commit the current layout. |
| 恢复与备份 | Restore a previous configuration. |

Run only one editor at a time. To verify a build, run `bash Pulse/check.sh` from a logged-in Mac desktop. Hardware behavior varies by Mac and MTMR version.

Third-party licenses apply to their respective projects. No license has been selected for the original Pulse code.
