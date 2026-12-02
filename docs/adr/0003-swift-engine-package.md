# ADR-0003: Движок тренировки — Swift Package, общий для iPhone и Watch

**Status:** Proposed
**Date:** 2026-12-02
**Deciders:** владелец

## Context
Go не собирается под watchOS (цели `gomobile`: android, ios, iossimulator, macos, maccatalyst). Стек задан владельцем: Swift + SwiftUI. Сейчас логика плана и таймеров продублирована в React и в `WatchSession.swift`.

## Decision
`TurnikEngine` — Swift Package без UI, сети и HealthKit; общий для iPhone и Watch; чистая `reduce`. Слой устройства (HealthKit, WatchConnectivity, хранилище, аудио) реализует протоколы движка.

## Options Considered
- **A. Swift Package (выбрано)** — одна реализация для обоих Apple-устройств, тестируется `swift test` без устройства.
- **B. Go Mobile** — не покрывает watchOS; оставлен как предмет оценки для общей логики вне часов (П-6).
- **C. Kotlin Multiplatform / Rust** — отклонено: добавляет второй язык в Apple-часть, watchOS у KMP в Beta; владелец задал стек.

## Consequences
- Проще: одна копия логики на двух устройствах; тесты без железа.
- Сложнее: Android потребует собственной реализации; поддерживать общие сценарии-эталоны.
- Пересмотреть: после П-6 и решения по Android.

## Action Items
1. [ ] Определить протоколы `JournalStore`, `Clock`, `SessionController`
2. [ ] Перенести правила плана с характеризующими тестами
