# Prywatność w aplikacji Pulpit

Pulpit jest niezależnym forkiem TailRemote dla iPada. Nie ma własnego konta, usługi pośredniczącej ani modułu analitycznego. Korzysta z tunelu zestawionego przez aplikację [Tailscale](https://tailscale.com/privacy-policy) i z systemowego udostępniania ekranu macOS.

## Co zapisuje aplikacja

- Nazwa, adres IPv4 Maca, krótka nazwa użytkownika i ustawienia sterowania trafiają do preferencji aplikacji na iPadzie. Mogą być częścią kopii zapasowej urządzenia.
- Hasło jest domyślnie używane tylko do bieżącego logowania. Po włączeniu „Zapamiętaj hasło” Pulpit zapisuje je w pęku kluczy dopiero po udanym logowaniu. Element jest dostępny na odblokowanym urządzeniu, bez synchronizacji z innymi urządzeniami. Przy użyciu zapisanej wartości aplikacja prosi o potwierdzenie tożsamości przez iPadOS.
- Wyłączenie „Zapamiętaj hasło” usuwa hasło dla wybranego konta. Usunięcie profilu czyści hasła wszystkich kont tego Maca w Pulpicie. Zrób to przed odinstalowaniem aplikacji, gdyż pęk kluczy może przeżyć reinstalację.
- Obraz i zdarzenia sterowania są przetwarzane w pamięci. Pulpit nie nagrywa sesji. Zasłania widok po utracie aktywności i rozłącza sesję po przejściu w tło. Nie synchronizuje schowka.
- Aplikacja zapisuje w logu systemowym etapy nawiązywania połączenia i ich czas. Diagnostyka systemowa i narzędzia deweloperskie mogą zawierać dodatkowe informacje o sieci i urządzeniach.

## Pliki na Macu

Plik `Config/Local.xcconfig` zawiera adres, nazwę Maca i login, które trafiają także do pakietu aplikacji. `Config/Signing.xcconfig` wskazuje zespół Apple i może określać identyfikator aplikacji. Oba są pomijane przez Git. Te pliki i gotową aplikację z prywatnym profilem zachowaj dla siebie. Do publicznej kompilacji usuń dane lokalne z konfiguracji.

Opcjonalny eksport `TailscaleMacs.json` zawiera dane komputerów z sieci. Po ręcznym imporcie usuń źródłową kopię, kiedy przestanie być potrzebna. Jeśli aplikacja odnajdzie plik o tej nazwie we własnym katalogu Documents, usunie tę kopię po pomyślnym imporcie.
