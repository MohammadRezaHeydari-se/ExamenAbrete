# ExamenAbrete

Examensarbete inom DevOps Engineer (DEVOPS25) vid Nackademin.

## Syfte

Projektet undersöker hur virtuella Linuxmaskiner kan skapas, övervakas och avvecklas automatiskt med Hyper-V och Zabbix.

## Labbmiljö och status

Labbmiljön körs på Windows Server 2022 med Hyper-V i en labbmiljö. Zabbix Server och webbgränssnittet kör version 7.0.32 på Ubuntu Server 24.04.5 LTS i den virtuella maskinen `exa-zabbix`, tillsammans med PostgreSQL och Apache.

Grundinstallationen är verifierad. Zabbix visar att servern körs och tar emot CPU-mätdata från sin egen Linux-VM. Zabbix tar nu emot mätdata från den separata Linux-VM:n `exa-linux-01`. Automatiskt skapade Ubuntu-kloner har också anslutits till Zabbix. Menyn och avvecklingsflödet återstår att verifiera i labbet.

## Planerat arbetsflöde

1. Ett kommando skapar och startar en Linux-VM, väntar tills den är redo, installerar och konfigurerar Zabbix-agenten och verifierar att Zabbix tar emot färska mätdata.
2. Ett separat kommando tar bort maskinen från övervakningen och raderar den därefter i Hyper-V. Testet ska visa att planerad avveckling inte orsakar falska larm.

## Kör VM-menyn

Öppna Windows PowerShell 5.1 som administratör på Hyper-V-värden. Använd samma Windows-konto som sparade den krypterade API-tokenen. Menyn öppnar vid behov en SSH-tunnel till Zabbix i ett separat fönster. Tokenen läses från `%LOCALAPPDATA%\ExamenAbrete-zabbix-token.txt`.

```powershell
.\scripts\ExaVmMenu.ps1
```

- **Create a VM** startar den befintliga Ubuntu-mallen. Bas-VM:n ska vara avstängd och Windows ADK:s Oscdimg ska vara installerat.
- **List VMs and show details** visar en numrerad Hyper-V-lista. Välj ett nummer för att se nät, IP, CPU, minne och VHDX-storlek. När Zabbix har mätvärden visas också gäst-OS och volymvärden med tidpunkt. Värden för ledigt utrymme visas när en sådan mätpunkt finns.
- **Remove a lab VM** listar labb-VM:ar. Välj en VM, granska förhandsvisningen och skriv `0000` för att genomföra borttagningen. Övervakningen inaktiveras och kontrolleras först. Därefter tas VM:n och dess verifierade VHDX bort. Den inaktiverade värdposten finns kvar i Zabbix.
- **Resume Zabbix monitoring** visar startade labb-VM:ar med inaktiverad övervakning. Bekräfta med `YES`. Hyper-V måste rapportera samma IP som Zabbix använder för agenten.

Vid avveckling och slutfört byte tas den gamla klonmappen bort efter att dess VHDX har raderats. Verktyget tar bort seed-filer och tomma kataloger. En mapp med andra filer, omdirigeringar eller referenser från en registrerad VM eller checkpoint lämnas för granskning.

## Säkerhetskopiering och återställning

- **Back up a VM** exporterar den valda VM:n till `C:\ExaBackups\<VM-ID>\<VM-namn>-<ååmmdd>`. Datumet anges i UTC. Vid flera exporter samma dag läggs `-02`, `-03` och så vidare till. Gallringen använder exportens fullständiga sluttid. Den senaste slutförda exporten per VM-ID sparas. Äldre exporter i den nya katalogstrukturen rensas efter en lyckad export. Det behövs tillfälligt plats för den nya exporten medan den tidigare finns kvar.
- **Restore a VM for offline testing** listar exporter under `C:\ExaBackups`. Välj en export med dess nummer och ange ett basnamn som börjar med `exa-restore-`. Menyn lägger till UTC-datum och vid behov ett löpnummer. Den skapar en kopia med nytt Hyper-V-ID under `C:\VMS`, kopplar bort nätet och stänger av automatisk start. Starta kopian manuellt och kontrollera den i konsolen. Äldre manuella exporter kan också användas som källa.

- **Replace a lab VM with a tested restore** kräver en startad, övervakad Linux-klon och en startad, frånkopplad kopia från alternativ 6. Kontrollera kopian i konsolen. Välj den under alternativ 7 och bekräfta borttagningen av originalet med `0000`. Verktyget matchar kopian mot originalets Hyper-V-ID från exporten, pausar övervakningen och flyttar nätanslutningen med originalets MAC-adress. När Hyper-V rapporterar en labb-IP och samma Zabbix-värd har fått ett nytt minnesvärde får kopian originalets namn och originalets VM och VHDX tas bort. Fel före borttagningen utlöser ett försök att återställa originalets nät och övervakning.
- Använd en ny kopia för testet. Kopior skapade innan käll-ID sparades visas inte i alternativ 7. Originalet måste ha sin VHDX på standardplatsen `C:\VMS\<namn>\<namn>.vhdx` och sakna checkpoints. Den ersättande VM:n behåller sin egen VHDX-sökväg, så standardflödet för borttagning och ytterligare automatiska byten behöver stöd för den sökvägen.

Se [rapportutkastet](docs/rapport.md) och [projektchecklistan](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/issues/2).
