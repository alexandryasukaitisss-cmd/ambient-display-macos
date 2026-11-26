# AmbientDisplay

[![CI](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/actions/workflows/ci.yml/badge.svg)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/alexandryasukaitisss-cmd/ambient-display-macos)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[English](README.md) · [Релизы](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases) · [MIT](LICENSE)

**Автояркость для любого внешнего DDC-монитора на macOS — короткий локальный замер освещённости с веб-камеры и плавная аппаратная регулировка через BetterDisplay.**

![Превью AmbientDisplay в macOS menu bar](docs/preview.png)

Большинство внешних 4K/QHD-мониторов не имеют датчика освещённости. **AmbientDisplay** решает эту задачу прямо из строки меню macOS: делает короткий замер средней освещённости с камеры, сразу закрывает сессию камеры и плавно подстраивает аппаратную яркость монитора (DDC VCP `0x10`) через [BetterDisplay](https://betterdisplay.pro/).

## Возможности

- **Любой внешний DDC-монитор** — оставьте поле Display пустым для автоматического выбора внешнего экрана (`-external`) или введите часть названия монитора (`LG`, `Dell`, `BenQ`).
- **Короткие замеры без удержания камеры** — камера открывается на долю секунды для расчёта одного усреднённого пикселя `CIAreaAverage`, кадры никуда не сохраняются и не отправляются.
- **Плавная кривая без рывков** — быстрее приглушает свет при выключении ламп (`α = 0.38`) и мягче повышает яркость (`α = 0.22`), использует зону нечувствительности 2% и ограничение шага (`-10%` / `+6%`).
- **Вечерний предел яркости и калибровка базы** — бережёт глаза вечером и корректно ставит замеры на паузу во время сна Mac.

## Установка

### Homebrew (рекомендуется)

```sh
brew install --cask alexandryasukaitisss-cmd/tap/ambientdisplay
```

### Прямое скачивание

Скачайте `AmbientDisplay-0.2.0-macos-arm64.zip` из [GitHub Releases](https://github.com/alexandryasukaitisss-cmd/ambient-display-macos/releases), распакуйте и перенесите `AmbientDisplay.app` в `/Applications`.

> [!NOTE]
> **Первый запуск на macOS (без платной нотаризации Apple):** Готовые сборки подписаны ad-hoc, поэтому при первом запуске Gatekeeper покажет предупреждение *«Apple не удалось подтвердить, что файл «AmbientDisplay» не содержит вредоносного ПО»*. Чтобы открыть один раз:
> - **Без Терминала:** нажмите **«Готово»** (не *«Переместить в Корзину»*), откройте **Системные настройки → Конфиденциальность и безопасность**, прокрутите до блока **Безопасность** и нажмите **«Всё равно открыть»**.
> - **Или через Терминал:** `xattr -dr com.apple.quarantine /Applications/AmbientDisplay.app`

### Сборка из исходников

```sh
git clone https://github.com/alexandryasukaitisss-cmd/ambient-display-macos.git
cd ambient-display-macos
chmod +x script/build_and_run.sh
./script/build_and_run.sh --run
```

## Тесты

```sh
swift test
```

## Лицензия

MIT. См. [LICENSE](LICENSE).
