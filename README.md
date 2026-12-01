# WhatsUT dla Ubuntu Desktop (amd64 / Snap)

**WhatsUT** to lekki, natywny klient towarzyszący WhatsApp dla **Ubuntu Desktop (x86_64 / amd64)** dystrybuowany jako paczka **Snap** (`confinement: strict`, `base: core22`). Zachowuje pełny parytet funkcjonalny 1:1 z aplikacją **WhatsUT v0.1.5** dla Ubuntu Touch oraz pełną kompatybilność połączeń głosowych P2P i trybu Multi-Device między telefonem a komputerem.

> **Zastrzeżenie**: WhatsUT jest niezależnym projektem open-source (GPL-3.0) i nie jest powiązany z WhatsApp LLC / Meta Platforms, Inc.

## Najważniejsze funkcje

* **Parowanie kodem QR lub 8-znakowym kodem z numeru telefonu**: natywne wsparcie dla obu metod łączenia urządzenia towarzyszącego WhatsApp Multi-Device (`GetQRChannel` + `PairPhone`).
* **Ergonomiczny interfejs desktopowy (Qt Quick Controls 2 / Material)**:
  * Układ dwukolumnowy (`SplitView`): lista czatów z wyszukiwaniem (`Ctrl+F`) i aktywna rozmowa.
  * Obsługa klawiatury: `Enter` wysyła wiadomość, `Shift+Enter` wstawia nową linię, `Ctrl+N` nowy czat, `Ctrl+,` ustawienia, `Ctrl+Q` wyjście.
  * Zasobnik systemowy (`QSystemTrayIcon`) z licznikiem nieprzeczytanych i minimalizacją do tła.
  * Wybór załączników przez natywny portal **XDG Desktop Portal** oraz **Drag & Drop** plików bezpośrednio na okno czatu.
* **Pełny parytet z WhatsUT v0.1.5 (Ubuntu Touch)**:
  * Obecność kontaktu na żywo (`pisze...`, `nagrywa audio...`, `aktywny teraz`, `ostatnio aktywny...`).
  * Kropki statusu wysłanych wiadomości: biała (`SENT`), ciemnoszara (`DELIVERED`), niebieska (`READ`).
  * Kolorowe reakcje emoji (`fonts-noto-color-emoji`), menu kontekstowe PPM i powiadomienia desktopowe (`org.freedesktop.Notifications` + znacznik na docku).
  * **Szyfrowane połączenia audio P2P WhatsUT-do-WhatsUT** (Pion WebRTC v4 + DTLS-SRTP + G.711 PCMU 8kHz mono + PulseAudio/PipeWire) w 100% zgodne z WhatsUT na Ubuntu Touch, z opcjonalną obsługą serwera TURN i wyciszaniem dzwonka Multi-Device.
  * Alerty przychodzących połączeń z oficjalnego WhatsApp z przyciskiem **Odrzuć**.

## Budowanie paczki Snap (`.snap`)

```bash
sudo snap install snapcraft --classic
sudo snap install lxd
sudo lxd init --auto

cd /home/surface/whatsut
snapcraft --use-lxd
```

### Instalacja lokalnej paczki Snap i podłączenie mikrofonu

```bash
sudo snap install --dangerous ./whatsut_0.1.5_amd64.snap
sudo snap connect whatsut:audio-record
whatsut
```

## Budowanie natywne na Ubuntu Desktop (bez Snapa)

Wymagane pakiety systemowe:
`gcc g++ cmake pkg-config golang-go (>= 1.24) libpulse-dev qtbase5-dev qtdeclarative5-dev qtquickcontrols2-5-dev libqt5svg5-dev qml-module-qtquick2 qml-module-qtquick-controls2 qml-module-qtquick-layouts qml-module-qtquick-window2 qml-module-qtgraphicaleffects fonts-noto-color-emoji`

```bash
chmod +x scripts/build-local.sh
./scripts/build-local.sh
```

## Licencja

GNU General Public License v3.0 — szczegóły w pliku [LICENSE](LICENSE).
