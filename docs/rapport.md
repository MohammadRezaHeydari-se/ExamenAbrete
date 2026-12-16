# Automatiserad livscykel och övervakning av Linux-VM:ar

**Mohammad Reza Heydari · DevOps Engineer, DEVOPS25 · Nackademin**
Examensrapport DEVOPS25 · december 2026

Arbetsplats: Nackademins skollabb

## Sammanfattning

Jag byggde en labbmiljö på skolans Windows Server 2022 med Hyper-V och en separat Zabbix-server. När jag väljer att skapa en Ubuntu-klon i PowerShell-menyn startar en kedja som skapar VM:n, installerar Zabbix-agenten, registrerar värden och väntar på ett nytt minnesvärde. Vid planerad avveckling stängs övervakningen av innan VM:n tas bort. Jag provade också export och återställning samt ett webbtest där HAProxy flyttade trafik till en reserv när Nginx stoppades på en ordinarie webbserver. Zabbix registrerade felet och markerade sedan problemet som löst. Under själva omslaget fick en av testförfrågningarna inget HTTP-svar. Projektet visar hur skapande, övervakning och avveckling kan samlas i ett verktyg. Vid avveckling sparas värdposten i Zabbix tills den rensas separat.

## Innehåll

1. [Projektarbetet](#1-projektarbetet)
   - [Bakgrund, syfte och frågeställningar](#11-bakgrund-syfte-och-frågeställningar)
   - [Avgränsningar](#12-avgränsningar)
   - [Metod och genomförande](#13-metod-och-genomförande)
   - [Resultat och diskussion](#14-resultat-och-diskussion)
   - [Slutsats](#15-slutsats)
2. [Referenser och bilagor](#2-referenser-och-bilagor)

## 1. Projektarbetet

### 1.1 Bakgrund, syfte och frågeställningar

I genomgången betonade Mikael Lonnroos att det centrala var själva kedjan. Ett kommando eller menyval ska kunna starta arbetet och vänta in VM:n. Därefter ska agenten installeras och värden bli synlig med mätdata. Vid borttagning ska övervakningen kopplas bort först så att planerad avveckling inte behandlas som ett oväntat avbrott. Redovisningen ska visa hur flödet fungerar med en inspelning eller livedemo och kompletteras med en rapport.

När flera testmaskiner skapas och tas bort för hand finns det fler ställen där arbetet kan stanna. En VM kan vara igång men sakna mätdata. En borttagen VM kan också stå kvar som aktiv i Zabbix och ge larm. I min första plan tänkte jag använda VirtualBox hemma. Hårdvaran och det lediga diskutrymmet gjorde att jag flyttade arbetet till skolans labb och använde Hyper-V där. I lärarens skiss fanns både servrar med agent och nätutrustning med SNMP. Jag använde skissen för att avgränsa mitt arbete till servrarna och till hur en ny VM går från att vara en kopia till att bli övervakad [1].

Syftet var att bygga och testa ett arbetsflöde där en användare kan skapa en Ubuntu-VM, få in ett verifierat mätvärde i Zabbix och avveckla VM:n i rätt ordning. Jag ville också undersöka vad som händer med ett webbanrop när en av två ordinarie webbservrar tappar sin tjänst.

1. Hur kan ett menyval skapa en Ubuntu-VM och verifiera att Zabbix tar emot färska mätvärden?
2. Hur kan en planerad avveckling stänga av övervakningen före borttagning och vilka uppgifter ligger kvar efteråt?
3. Vad visar Zabbix och klientens testlogg när en webbserver faller bort och sedan kommer tillbaka?

### 1.2 Avgränsningar

- Automatiserad installation gäller Ubuntu 24.04 på en fysisk Hyper-V-värd. Windows Server 2022 är värdplattformen och dess disk övervakas med en manuellt konfigurerad agent. Automatiserad installation av Windows-gäster och SNMP ingår inte.
- Jag valde passiv agentövervakning enligt den muntliga genomgången. Den skriftliga uppgiften anger aktiv agent och automatisk rensning av VM:ns data. Den körda lösningen använder passiv agent och inaktiverar värdposten vid avveckling. Full rensning i Zabbix gjordes separat [1, 2].
- Webbtestet gäller bortfall av Nginx på en VM. Reserven är påslagen. Testet omfattar en fysisk värd och en HAProxy-instans.
- Backup och återställning gäller lokala Hyper-V-exporter. Den testade lagringsgrenen inför behållning av senaste exporten per VM. Det genomförda borttagningstestet gällde VM, disk och mapp. Backupretention testades inte separat i den körningen.

### 1.3 Metod och genomförande

Windows Server kör Hyper-V. Zabbix 7.0.32 kör på Ubuntu i `exa-zabbix` tillsammans med PostgreSQL och Apache. Jag använde en avstängd Ubuntu 24.04-mall och en extern virtuell switch. De virtuella maskinerna får adresser via DHCP. Adresserna i driftguiden är de jag såg i slutlabbet.

```mermaid
flowchart TD
    W["Windows Server med Hyper-V"] --> B["Avstängd Ubuntu-mall"]
    W --> Z["Zabbix-server"]
    W --> C["Ubuntu-kloner"]
    Z -->|"Passiva kontroller, TCP 10050"| C
    Z -->|"Diskmätning, TCP 10050"| W
```

*Figur 1. Hyper-V-värden, Ubuntu-mallen och vägen för mätdata.*

Jag använde PowerShell för Hyper-V och Zabbix API eftersom båda ingår i samma arbetsflöde på Windows-värden. Ett litet NoCloud-media ger cloud-init klonens namn och en konfiguration som skapar egna SSH-värdnycklar och installerar agenten. Hyper-V visar den IP-adress som gästen fått via KVP. PowerShell registrerar IP-adressen i Zabbix och väntar på mätpunkten Available memory. Det sista steget var viktigt för mig. En värd i listan säger mindre än ett minnesvärde som faktiskt kommit in.

Jag valde passiv agentövervakning. Zabbix-servern frågar efter värdena på TCP 10050. Webbkontrollen är separat och frågar direkt efter `/health`. Det gjorde att jag kunde se att webbservern var nere samtidigt som själva Ubuntu-maskinen fortfarande var igång.

```mermaid
flowchart TD
    A["Välj Ubuntu i menyn"] --> B["Skapa klon och starta cloud-init"]
    B --> C["Vänta på IP via KVP"]
    C --> D["Registrera värden via Zabbix API"]
    D --> E["Vänta på Available memory"]
```

*Figur 2. Från menyval till mätvärde i Zabbix.*

#### Felsökning

- **Agenten gav tomt svar.** På den första Linux-VM:n kontrollerade jag agentens tjänst, port och tillåtna Zabbix-server. Jag verifierade sedan att nya mätvärden kom in i Latest data.
- **Ubuntu hade IP men Hyper-V visade ingen.** KVP-tjänsten saknade verktyg som motsvarade den körande kärnan. När rätt paket fanns och tjänsten fungerade kunde PowerShell läsa IP-adressen.
- **Secure Boot stoppade en klon.** Inställningen med ett fast mallnamn fungerade inte i den körningen. Den testade korrigeringen hämtade Secure Boot-inställningen och mallens ID från bas-VM:n. Efter att en ny PowerShell-session laddat modulen kunde jag skapa `exa-linux-16` och se mätvärden i Zabbix.
- **Den återställda VM:n fick ingen IPv4-adress.** Netplan matchade originalets MAC-adress. Vid bytet kopplade jag därför bort originalet först och flyttade MAC-adressen till kopian. Jag kontrollerade också SSH-nyckeln från Hyper-V-konsolen när en gammal IP-adress återanvändes.
- **Ansible nådde inte labbnätet från Kali.** SSH från Windows-värden fungerade. Jag placerade därför Ansible-kontrollern på `exa-linux-04` och kontrollerade värdnycklarna innan jag körde installationen.
- **Gamla VM-filer tog plats.** Vid ett test med lagringsändringen togs både VHDX och klonmapp bort. Vid en separat manuell städning av gamla VM-filer och exporter frigjordes 254,5 GiB.

### 1.4 Resultat och diskussion

#### Verifierade resultat

| Test | Resultat i labbet |
| --- | --- |
| Skapa och registrera Linux-klon | Menyn visade lyckad registrering efter ett nytt minnesvärde. Tre kloner byggdes därefter för webbtestet. |
| Planerad avveckling | För `exa-linux-16` visade loggen först avstängd övervakning och därefter borttagen VM, VHDX och klonmapp. Värdposten finns kvar som inaktiverad tills den tas bort separat. En separat tidsatt kontroll av Problems efter avvecklingen återstår som evidens. |
| Export och isolerad återställning | Exporten gick att importera med nytt VM-ID. Kopian kunde startas och kontrolleras utan att vara ansluten till den externa switchen. |
| Byte till återställd VM | Kopian av `exa-linux-13` fick originalets namn och fortsatte använda samma värdpost i Zabbix. Färsk data kom in från `10.6.69.40`. Originalets VM-ID och VHDX var borta efter bytet. Automatisk rollback efter korrigeringen testades inte separat. |
| Övervakning av Hyper-V-värden | Zabbix registrerade en diskvarning vid cirka 79 % användning och cirka 92 GB ledigt enligt gränssnittet. |
| Ansible och lastbalansering | CV Checker installerades på tre kloner med `failed=0` och `unreachable=0`. Den gemensamma adressen svarade via båda ordinarie webbservrarna. |

#### Feltest med CV Checker

Jag använde CV Checker som en applikation med en tydlig hälsokontroll. Ansible hämtar en bestämd källkodsversion, bygger Docker-imagen och installerar Nginx på tre VM:ar. Nginx skickar med `X-Backend` så att jag kan se vilken VM som faktiskt svarat. VM 04 kör HAProxy och är även Ansible-kontroller.

I det slutliga testet var 03 påslagen. När båda ordinarie servrarna är friska skickar HAProxy förfrågningar bara till 01 och 02. När antalet friska ordinarie servrar sjunker under två kan 03 också få trafik. Jag stoppade Nginx på 01 och loggade HTTP-status och svarande VM en gång per loop från 04.

| Tid i Stockholm, 14 december 2026 | Observation |
| --- | --- |
| Till 13:52:45 | 01 och 02 svarade växelvis med HTTP 200. |
| 13:52:46 | Zabbix registrerade HTTP-felet på 01. Testet registrerade en förfrågan utan HTTP-svar. |
| 13:52:50 | Den gemensamma adressen svarade med HTTP 200 från 02. |
| 13:52:51 | Första HTTP 200 från 03 via HAProxy. Därefter svarade 02 och 03. |
| Efter manuell start av Nginx | Zabbix visade Resolved. Nya förfrågningar gick åter till 01 och 02 medan 03 var fortsatt påslagen. |

Testet visar att HAProxy kan flytta trafik vid ett tjänstefel och gå tillbaka när tjänsten svarar igen. Det visar också att övergången kan märkas för klienten. En förfrågan fick inget svar i mätningen. CSV-filen använder UTC och tiderna i tabellen är omräknade till Stockholmstid.

#### Diskussion

Det jag fick att fungera var kedjan från en färdig Ubuntu-mall till en övervakad klon. I den dagliga användningen behövde jag inte logga in på den nya VM:n för att installera agenten. Labbet måste däremot förberedas med mall, nät, Zabbix och åtkomst till API:t. Vid behov måste SSH-tunneln öppnas och användaren ange lösenord. Vid avveckling krävs ett medvetet val och en bekräftelse eftersom disken tas bort. Att behålla den inaktiverade värdposten gör att nästa klon hoppar över namnet så länge posten finns kvar.

Lastbalanseringen skyddar mot felet som testades på en enskild webbserver. Alla VM:ar körs på samma fysiska värd och den gemensamma adressen går via en HAProxy-instans. Ett fel i den fysiska värden eller i HAProxy har därför annan påverkan. Jag visade automatisk omdirigering till en påslagen reserv. Automatisk start av en avstängd VM genom en Zabbix Action ingick inte i det testet.

### 1.5 Slutsats

Menyn skapade och registrerade Ubuntu-kloner med färska värden i Zabbix. Avvecklingen stängde av övervakningen före borttagning. Webbtestet visade att 03 tog trafik under avbrottet och gick tillbaka till reserv när 01 hade återhämtat sig. Zabbix visade både felet och återställningen. Klientloggen visade också en förfrågan utan svar under övergången.

Jag skulle fortsätta kontrollera färska mätvärden vid varje installation och börja spara en tidsatt kontroll av Problems vid avveckling. Vid återställning vill jag också framkalla ett fel och kontrollera att originalet får tillbaka nät och övervakning. Jag skulle sluta använda fasta Secure Boot-mallnamn och undvika att låta gamla värdposter ligga kvar efter städning, när historiken inte längre behövs.

## 2. Referenser och bilagor

### Referenser

1. Nackademin, Mikael Lonnroos, inspelad genomgång av examensuppgiften. Avsnitten om automatisering, övervakning, avveckling och demo vid cirka 35–42 och 51–56 minuter samt genomgångens skiss.
2. Nackademin, *DevOps Extra Assignment*, uppgiftsbeskrivning.
3. Nackademin, *Mall Examensarbete DEVOPS25*, *Handbok examensarbete 2025* och *Examensarbete information*, underlag för rapportens disposition.
4. [ExamenAbrete, källkod på GitHub](https://github.com/MohammadRezaHeydari-se/ExamenAbrete)

### Bilagor

1. [Driftguide med kommandon, nätkarta och tekniska referenser](driftguide.md)
2. [Presentationsmanus och lista över testunderlag](presentation.md)
