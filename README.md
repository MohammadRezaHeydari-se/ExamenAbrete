# ExamenAbrete

Examensarbete inom DevOps Engineer (DEVOPS25) vid Nackademin. Projektet automatiserar skapande, övervakning och avveckling av Ubuntu-VM:ar på Hyper-V. CV Checker används för att visa hur en webbapplikation kan fortsätta svara när en av två ordinarie webbservrar faller bort.

- [Examensrapport](docs/rapport.md)
- [Driftguide med kommandon, Zabbix och feltest](docs/driftguide.md)
- [Manus för presentation och demo](docs/presentation.md)

## Kom igång

På Windows Server 2022 öppnar jag Windows PowerShell 5.1 som administratör och kör följande från projektmappen.

```powershell
.\scripts\ExaVmMenu.ps1
```

Labbet behöver Hyper-V, en avstängd Ubuntu-mall, en fungerande Zabbix-server, Oscdimg från Windows ADK och en sparad API-token för Windows-kontot som kör menyn. Inställningar och förkontroller finns i [driftguiden](docs/driftguide.md). Om API-tunneln är stängd öppnas ett separat SSH-fönster för inloggning.

| Val | Vad menyn gör |
| --- | --- |
| 1 | Skapar en Ubuntu-klon, installerar agenten, registrerar värden och väntar på ett färskt minnesvärde i Zabbix. |
| 2 | Visar VM-information, IP och tillgängliga mätvärden. |
| 3 | Bekräftar borttagningen, stänger av övervakningen och tar därefter bort VM:n och dess verifierade VHDX. |
| 4 | Återupptar pausad övervakning för en startad VM med matchande IP. |
| 5 | Exporterar en VM till `C:\ExaBackups`. |
| 6 | Importerar en isolerad kopia med nytt Hyper-V-ID för kontroll i konsolen. |
| 7 | Byter till en kontrollerad återställning och tar bort originalet efter en färsk mätning. |
| 0 | Stänger menyn. |

## Var funktionerna finns

`main` innehåller Hyper-V-menyn och Restore-flödet. Den testade lagringsändringen och Secure Boot-korrigeringen finns på [feat/vm-storage-cleanup](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/tree/feat/vm-storage-cleanup). Ansible för CV Checker finns på [feat/cv-checker-ansible](https://github.com/MohammadRezaHeydari-se/ExamenAbrete/tree/feat/cv-checker-ansible). Driftguiden innehåller också de manuella HAProxy- och Zabbix-inställningarna som användes i labbet.

## Lagring och städning

När en labb-VM tas bort eller ersätts städar verktyget klonmappen efter att VHDX-filen har tagits bort. Mappar med oväntade filer eller referenser från en VM eller checkpoint lämnas kvar för granskning.

Den senaste slutförda exporten per VM-ID sparas. Äldre hanterade exporter rensas först när en ny export har slutförts.
