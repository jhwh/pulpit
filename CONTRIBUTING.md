# Rozwój i testowanie Pulpitu

Projekt używa SwiftUI i UIKit. Oryginał jest dostępny w [C4T4/TailRemote](https://github.com/C4T4/TailRemote). Adres serwera, login Maca i zespół do podpisu należą do lokalnych plików konfiguracji. Nie przechowuj ich w repozytorium.

Do uruchomienia wystarczy gotowy projekt Xcode. Po zmianie `project.yml` lub dodaniu plików źródłowych wykonaj `xcodegen generate` i sprawdź różnice w projekcie. Zależności i wersje pakietów opisują `project.yml` i `Package.resolved`. Do ręcznego uruchomienia na urządzeniu użyj [instrukcji instalacji](README.md).

## Testy bez fizycznego iPada

```sh
python3 -m unittest discover -s scripts -p 'test_*.py' -b
xcodebuild -project TailRemote.xcodeproj -scheme TailRemote \
  -destination 'platform=iOS Simulator,name=iPad mini (A17 Pro)' \
  -parallel-testing-enabled NO -collect-test-diagnostics never test
xcodebuild -project TailRemote.xcodeproj -scheme TailRemote \
  -configuration Release -destination 'generic/platform=iOS' \
  -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build
```

Jeśli brakuje symulatora, wybierz zainstalowanego iPada z `xcrun simctl list devices available` i podaj jego `id`. Testy interfejsu obracają urządzenie. Powinny być uruchamiane sekwencyjnie. W raporcie Xcode są zrzuty widoków z danymi testowymi.

- Testy profili i pęku kluczy korzystają z odrębnych usług i danych syntetycznych. Autoryzacja biometryczna w testach interfejsu jest zastąpiona zgodą testową.
- Test lokalny otwiera nasłuch wyłącznie na pętli zwrotnej. Klient RoyalVNCKit negocjuje połączenie, odbiera obrazy Raw i ZRLE oraz odsyła kliknięcia i klawisze. Serwer testowy potwierdza odebranie odpowiedzi logowania według jej długości. Nie weryfikuje prawdziwego hasła macOS.
- Zrzuty z symulatora pokazują wygenerowaną planszę. Osobne testy geometrii uwzględniają rozmiary mini A17 Pro i A20 Pro. Żaden z tych testów nie zastępuje połączenia z fizycznego iPada.

## Próba na urządzeniu

1. Przed podaniem hasła sprawdź, że wyłączenie Tailscale blokuje test połączenia. Włącz VPN i porównaj adres z aktualnym adresem Maca w Tailscale.
2. Użyj „Sprawdź połączenie”, a następnie zaloguj się bez zapisywania hasła. Sprawdź aktualizację obrazu, np. przesuwając okno na Macu.
3. Na iPadzie sprawdź dotyk, powiększenie, przewijanie, zmianę orientacji i dolny gładzik. W pustym dokumencie wpisz „Zażółć gęślą jaźń”, użyj Return, Backspace oraz skrótu ⌘A.
4. Sprawdź rozłączenie po przejściu w tło. Jeśli chcesz zapamiętać hasło, potwierdź dostęp przy następnym logowaniu i sprawdź jego usunięcie.
5. Powtórz próbę w innej sieci niż sieć lokalna Maca. Test z Maca do iPada przez Tailscale nie potwierdza dostępu z iPada do usługi na Macu.

## Weryfikacja z 24 grudnia 2026

W Xcode 27.0 na każdym z czterech symulatorów przeszło 57 testów modułów i połączenia lokalnego oraz 11 testów interfejsu. Jeden scenariusz na urządzenie jest pomijany celowo. Na iPadach testujemy dolny gładzik, a na iPhonie kompaktowy pasek i domyślny tryb gładzika.

| Symulator | System | Udane | Pominięte | Błędy |
| --- | --- | ---: | ---: | ---: |
| iPad mini (A17 Pro) | 27.0 | 68 | 1 | 0 |
| iPad mini (A17 Pro) | 26.0.1 | 68 | 1 | 0 |
| iPad Pro 11″ (M5) | 26.0.1 | 68 | 1 | 0 |
| iPhone 17 Pro | 26.0.1 | 68 | 1 | 0 |

Przeszło też 8 testów skryptów instalacji i przygotowania profilu. Sprawdziliśmy obie kompilacje Release na ARM64. W kopii z samych plików repozytorium pola adresu, nazwy komputera i loginu są puste. Lokalna kompilacja ma podpis i profil zgodne z urządzeniem. Test połączenia lokalnego sprawdza również zwolnienie przycisku myszy po zmianie rozdzielczości w trakcie przeciągania.

Na fizycznym iPadzie mini A20 Pro z iPadOS 27.3 sprawdziliśmy wcześniejszą kompilację Release 1.0.0 (1). Zweryfikowaliśmy instalację, logowanie do usługi udostępniania ekranu macOS oraz dwukierunkową transmisję między adresami Tailscale na porcie TCP 5900. Próba odbyła się w tej samej sieci lokalnej. Po przeglądzie kodu poprawiliśmy m.in. zachowanie przy zmianie rozdzielczości i powtarzanie klawiszy. Te poprawki zweryfikowaliśmy w symulatorze. Pozostają do sprawdzenia na urządzeniu z fizyczną klawiaturą, podobnie jak dostęp z innej sieci i odblokowanie zapisanego hasła biometrią.

## Zmiana dla TailRemote

Gałąź [ipad-layout](https://github.com/jhwh/pulpit/tree/ipad-layout) zawiera osobną propozycję dla oryginalnego TailRemote. Zachowuje konfigurację iPhone’a jako domyślną i umożliwia użycie szerszego układu po lokalnym włączeniu iPada w Xcode. Na zrzutach z symulatora iPada mini widać [oryginalny formularz](docs/tailremote/ipad-mini-before.png) i [wersję dwukolumnową](docs/tailremote/ipad-mini.png). Oba pokazują ten sam profil testowy.
