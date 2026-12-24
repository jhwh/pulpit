# Pulpit na iPada mini

*Control your Mac from an iPad over Tailscale. Pulpit is a native SwiftUI client with a Polish interface, direct touch, a portrait trackpad and Mac keyboard shortcuts. Build and install it with Xcode.*

Natywny klient iPadOS 17+ do obsługi Maca przez Tailscale. Po stronie Maca wystarczy systemowe **Udostępnianie ekranu**. Aplikacja używa bieżącej sesji pulpitu i konta macOS. Nie potrzebuje dodatkowego serwera, konta w usłudze Pulpit ani przekierowań na routerze.

To niezależny fork [TailRemote](https://github.com/C4T4/TailRemote/tree/1bcbd577a05fe95c96ea94d805ad6520c8dd3bfd) na [licencji MIT](LICENSE). Nazwy projektu oraz schematu w Xcode pozostały takie jak w oryginale. Ikona na iPadzie ma podpis **Pulpit**.

<p align="center">
  <img src="docs/ipad-mini/poziom.png" width="65%" alt="Pulpit testowy na iPadzie mini w poziomie">
  <img src="docs/ipad-mini/gladzik.png" width="28%" alt="Pulpit i dolny gładzik po obrocie do pionu">
</p>

[Dodawanie Maca](docs/ipad-mini/konfiguracja.png) · [Logowanie](docs/ipad-mini/logowanie.png) · [Pulpit w poziomie](docs/ipad-mini/poziom.png) · [Gładzik w pionie](docs/ipad-mini/gladzik.png) · [Klawiatura](docs/ipad-mini/klawiatura.png) · [Skróty](docs/ipad-mini/skroty.png)

Zrzuty pochodzą z symulatora iPada mini (A17 Pro). Pokazują fikcyjny profil i ekran testowy. Zdjęcia i dane z fizycznego Maca nie są potrzebne do testów.

## Pobranie i podpisanie projektu

Potrzebujesz Maca z Xcode, konta Apple dodanego w Xcode i iPada z iPadOS 17 lub nowszym. Pobierz kod i otwórz gotowy projekt.

```sh
git clone https://github.com/jhwh/pulpit.git
cd pulpit
open TailRemote.xcodeproj
```

Wybierz schemat **TailRemote**. Na symulatorze wystarczy **⌘R**. Na własnym urządzeniu wybierz w Xcode **TailRemote → Signing & Capabilities** i swój zespół Apple lub skonfiguruj [instalator dla iPada mini](#instalacja-z-xcode-i-ponowne-podpisanie). Po zmianie zespołu w oknie Xcode sprawdź różnice w projekcie. Identyfikator zespołu może trafić do śledzonego pliku `project.pbxproj`.

## Pierwsze uruchomienie

1. **Połącz oba urządzenia z Tailscale.** Na iPadzie otwórz Tailscale i odszukaj Maca w tej samej sieci. Sprawdź jego [adres IPv4](https://tailscale.com/docs/concepts/tailscale-ip-addresses). Aplikacja korzysta z osobnego klienta Tailscale w systemie.
2. **Włącz udostępnianie na Macu.** Wybierz Ustawienia systemowe → Ogólne → Udostępnianie → ⓘ obok [Udostępniania ekranu](https://support.apple.com/pl-pl/guide/mac-help/mh11848/mac). Włącz usługę. W sekcji **Dopuszczaj** wybierz **Tylko ci użytkownicy**, dodaj swoje konto i sprawdź, kto jeszcze ma dostęp. Zostaw wyłączone osobne hasło VNC i możliwość proszenia o kontrolę przez dowolną osobę. Jeśli aktywne jest firmowe Zdalne zarządzanie, skonsultuj zmianę z administratorem.
3. **Przygotuj iPada do instalacji.** Podłącz go kablem do Maca, odblokuj i potwierdź zaufanie. W Ustawieniach iPada wybierz Prywatność i ochrona → [Tryb dewelopera](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device). Po restarcie odblokuj iPada i potwierdź wybór. Jeśli opcji brakuje, najpierw sparuj iPada w Xcode. Jeśli na Macu jest dostępne narzędzie `idevicedevmodectl`, instalator może pokazać tę pozycję w Ustawieniach. Zamknij i ponownie otwórz Ustawienia na iPadzie. O włączeniu trybu i restarcie decydujesz na iPadzie.
4. **Zainstaluj.** Wybierz swojego iPada w Xcode i naciśnij **⌘R**. Jeśli masz skonfigurowany instalator, możesz też kliknąć dwukrotnie [Instaluj na iPadzie.command](Instaluj%20na%20iPadzie.command). Skrypt wybierze jedynego dostępnego fizycznego iPada mini, uruchomi Xcode, zbuduje wersję Release, zainstaluje ją i spróbuje otworzyć. Podpisywanie automatyczne może zarejestrować urządzenie i identyfikator aplikacji na wybranym koncie Apple. Skrypt sprawdza podpis, zgodność profilu z urządzeniem i jego datę ważności. Nie zmienia ustawień Tailscale, udostępniania ani zapory.
5. **Potwierdź zaufanie, jeśli poprosi o to iPadOS.** Otwórz Ustawienia → Ogólne → VPN i urządzenia zarządzane → Aplikacja dewelopera. Wybierz własne konto Apple, upewnij się, że pod nim widnieje Pulpit i stuknij **Zaufaj**. Otwórz aplikację.
6. **Połącz się.** Odłącz kabel. W aplikacji porównaj adres z adresem Maca w Tailscale i stuknij **Sprawdź połączenie**. Test sprawdza odpowiedź usługi bez wysyłania hasła. Potem wpisz w aplikacji hasło, którym logujesz się do Maca po restarcie, i wybierz **Połącz z Makiem**. Nazwa konta to wynik polecenia `whoami` na Macu. Jeśli iPad poprosi o dostęp do sieci lokalnej, zezwól na niego dla Pulpitu.

**Ważne.** Usługa macOS może być osiągalna również w sieci lokalnej. Nie przekierowuj portu TCP 5900 na routerze. W regułach Tailscale zezwól na ten port dla zaufanego iPada. Nie zostawiaj komputera uśpionego. Uśpienie samego ekranu i uśpienie Maca to różne stany.

## Sterowanie bez dodatkowych akcesoriów

| Czynność | Gest lub przycisk |
| --- | --- |
| Kliknięcie i dwuklik | Stuknij raz lub dwa razy w obraz. W trybie gładzika klikniesz w miejscu kursora. |
| Precyzyjne celowanie | Obróć iPada do pionu i przesuwaj palec po dolnym gładziku. Opcje „…” pozwalają go wyłączyć. |
| Przeciąganie | Przytrzymaj palec nieruchomo, potem go przesuń. |
| Prawy przycisk | Stuknij dwoma palcami lub użyj przycisku na pasku. |
| Przewijanie | Przesuwaj dwa palce po gładziku lub po dopasowanym pulpicie. Przy powiększeniu gest na obrazie przesuwa widok. |
| Powiększenie | Rozsuń palce lub użyj lupy przy kursorze. Przycisk ze strzałkami przywraca cały obraz. |
| Pisanie | Dotknij ikony klawiatury. W poziomie widok przybliży okolicę kursora. Z klawiaturą sprzętową możesz pisać od razu. |
| Skróty | Przycisk ⌘ otwiera m.in. Spotlight, zmianę aplikacji, kopiowanie i wklejanie wewnątrz Maca. |
| Koniec pracy | Stuknij czerwony przycisk lub przenieś aplikację w tło. Rozłączenie nie blokuje Maca. |

## Instalacja z Xcode i ponowne podpisanie

W katalogu projektu utwórz lokalną konfigurację. Jeśli plik już istnieje, zachowaj dotychczasowe wartości.

```sh
cp -n Config/Signing.xcconfig.example Config/Signing.xcconfig
open -e Config/Signing.xcconfig
```

Wpisz własny 10-znakowy identyfikator zespołu Apple w miejscu `XXXXXXXXXX` oraz unikatowy identyfikator aplikacji zamiast `org.example.MyPulpit`. Bez drugiej linii Xcode i instalator użyją `io.github.jhwh.Pulpit`. Do odnowienia instalacji potrzebujesz tych samych identyfikatorów co poprzednio. Unikaj zmiany globalnego `PRODUCT_BUNDLE_IDENTIFIER`, bo Xcode może ją zastosować również do zależności.

Opcjonalne polecenie `python3 scripts/prepare-mac.py` odczyta adres i login z tego Maca. Pomiń je, jeśli wolisz dodać Maca ręcznie na iPadzie. Oba pliki z ustawieniami lokalnymi są ignorowane przez Git. Podpisanej aplikacji zawierającej te dane nie publikuj.

Stan Maca i podłączonego iPada mini sprawdzisz bez instalacji lub rejestracji u Apple. Drugie polecenie uruchamia instalację.

```sh
"./Instaluj na iPadzie.command" --check
"./Instaluj na iPadzie.command"
```

Jeśli korzystasz z bezpłatnego [Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account), profil podpisu wygasa po 7 dniach. Gdy profil wygaśnie, podłącz odblokowanego iPada, uruchom ponownie instalator i użyj tego samego zespołu. Nie usuwaj wcześniej aplikacji.

Profil utworzony przez `prepare-mac.py` trafia do `Config/Local.xcconfig` i zostaje dodany przy pierwszym uruchomieniu. W istniejącej instalacji wybierz nazwę komputera → **Dodaj Maca**, żeby zapisać inny adres. Aplikacja nie przenosi hasła na nowy adres. Bez pliku lokalnego ten sam formularz pozwala dodać pierwszy komputer ręcznie.

## Gdy coś nie działa

- **iPad jest widoczny w Tailscale, a Xcode go nie widzi.** Sprawdź kabel, zaufanie i Tryb dewelopera. Połączenie Tailscale służy do obsługi pulpitu. Instalacja wymaga sparowania z Xcode.
- **Aplikacja prosi o włączenie Tailscale.** Sprawdź, czy VPN Tailscale jest aktywny na iPadzie i czy adres jest aktualny. Wyłączony tunel, inny VPN lub nieprawidłowa trasa blokują próbę logowania.
- **Mac nie odpowiada.** Sprawdź, czy jest wybudzony, czy działa Udostępnianie ekranu i czy reguły dostępu pozwalają iPadowi dotrzeć do portu 5900. Po restarcie z FileVault może być potrzebne lokalne odblokowanie.
- **Hasło odrzucone.** Sprawdź krótką nazwę użytkownika, hasło do macOS oraz listę dozwolonych osób. Wyłącz „Zapamiętaj hasło”, jeśli chcesz usunąć zapisaną wartość dla tego konta.
- **Obraz jest za mały.** Użyj iPada w poziomie, powiększ fragment przy kursorze albo zmniejsz rozdzielczość na Macu. Przy dużych monitorach warto sprawdzić obie orientacje.

Aplikacja obsługuje obraz i sterowanie. Nie przesyła dźwięku, plików ani zawartości schowka między urządzeniami. Osoba przy Macu może widzieć ekran i działania użytkownika. Więcej informacji zawierają [prywatność](PRIVACY.md), [bezpieczeństwo](SECURITY.md), [testy i rozwój](CONTRIBUTING.md) oraz [licencje zależności](THIRD_PARTY_NOTICES.md).
