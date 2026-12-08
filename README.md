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

Öppna Windows PowerShell 5.1 som administratör på Hyper-V-värden. Öppna den befintliga SSH-tunneln till Zabbix och använd samma Windows-konto som sparade den krypterade API-tokenen. Tokenen läses från `%LOCALAPPDATA%\ExamenAbrete-zabbix-token.txt`.

```powershell
.\scripts\ExaVmMenu.ps1
```

- **Create a VM** startar den befintliga Ubuntu-mallen. Bas-VM:n ska vara avstängd och Windows ADK:s Oscdimg ska vara installerat.
- **List VMs and show details** visar en numrerad Hyper-V-lista. Välj ett nummer för att se nät, IP, CPU, minne och VHDX-storlek. När Zabbix har mätvärden visas också gäst-OS och volymvärden med tidpunkt. Värden för ledigt utrymme visas när en sådan mätpunkt finns.
- **Remove a lab VM** listar labb-VM:ar. Välj en VM, granska förhandsvisningen och skriv `0000` för att genomföra borttagningen. Övervakningen inaktiveras och kontrolleras först. Därefter tas VM:n och dess verifierade VHDX bort. Den inaktiverade värdposten finns kvar i Zabbix.
- **Resume Zabbix monitoring** visar startade labb-VM:ar med inaktiverad övervakning. Bekräfta med `YES`. Hyper-V måste rapportera samma IP som Zabbix använder för agenten.

## Säkerhetskopiering och återställning

- **Back up a VM** exporterar den valda VM:n till `C:\ExaBackups\<VM-ID>\<VM-namn>-<ååmmdd>`. Datumet anges i UTC. Vid flera exporter samma dag läggs `-02`, `-03` och så vidare till. Gallringen använder exportens fullständiga sluttid. De två nyaste slutförda exporterna per VM-ID sparas. Äldre exporter i den nya katalogstrukturen rensas efter en lyckad export. Det behövs tillfälligt plats för en tredje kopia.
- **Restore a VM for offline testing** listar exporter under `C:\ExaBackups`. Välj en export med dess nummer och ange ett basnamn som börjar med `exa-restore-`. Menyn lägger till UTC-datum och vid behov ett löpnummer. Den skapar en kopia med nytt Hyper-V-ID under `C:\VMS`, kopplar bort nätet och stänger av automatisk start. Starta kopian manuellt och kontrollera den i konsolen. Äldre manuella exporter kan också användas som källa.

Se [rapportutkastet](docs/rapport.md) och [projektchecklistan](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/issues/2).
