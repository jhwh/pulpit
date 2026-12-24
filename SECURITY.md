# Bezpieczeństwo połączenia

Pulpit jest przeznaczony do kontrolowania własnego Maca z zaufanego iPada. Oba urządzenia muszą należeć do zaufanej sieci Tailscale.

## Granice ochrony

- Klient przyjmuje wyłącznie literał IPv4 z puli `100.64.0.0/10` z wyłączeniem adresu DNS Tailscale. Port usługi to TCP 5900. Przed połączeniem i przed przekazaniem poświadczeń aplikacja sprawdza lokalny adres źródłowy i aktywny interfejs tunelu `utun`. Ten test trasy nie potwierdza tożsamości dostawcy VPN ani komputera. Sprawdź adres z listą w Tailscale, zwłaszcza po usunięciu lub ponownym dodaniu Maca.
- Ochronę ruchu zapewnia [Tailscale](https://tailscale.com/docs/concepts/what-is-tailscale), w tym podczas używania pośrednika sieciowego Tailscale. Nie zakładaj, że sam protokół VNC zapewnia poufność obrazu. Włączając [Udostępnianie ekranu](https://support.apple.com/pl-pl/guide/mac-help/mh11848/mac), ogranicz dostęp do swojego użytkownika. Nie używaj przekierowań portów ani publicznych tuneli. Mac może być osiągalny także dla urządzeń w sieci lokalnej.
- Klient przekazuje dane logowania bibliotece RoyalVNCKit wyłącznie dla metody Apple Remote Desktop. Używa konta macOS. Odrzuca klasyczne hasło VNC i nie udostępnia sesji bez logowania. Pola mają limit 63 bajtów UTF-8 każde.
- Podgląd obrazu i sterowanie dotyczą sesji dostępnej na Macu. Zakończenie połączenia nie blokuje konta macOS. Przed odejściem zablokuj komputer.
- Instalator nie uruchamia serwera, nie zmienia uprawnień użytkowników i nie otwiera portów. Korzysta z usług Apple do podpisania lokalnej kompilacji. Sprawdź [jakie dane są zapisane lokalnie](PRIVACY.md).

Podczas opisywania problemów nie udostępniaj danych logowania, zrzutów prywatnego pulpitu, profili podpisu, pełnych logów ani identyfikatorów urządzeń. Błędy zależności zgłaszaj prywatnie właściwemu opiekunowi projektu.
