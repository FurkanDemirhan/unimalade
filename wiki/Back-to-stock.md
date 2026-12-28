# Back to Samsung's software

*[Türkçe](Samsung-yazilimina-donus)*

This deletes all apps and settings, and may delete internal storage. Copy your files first.

1. Get the official firmware for the GT-I8200Q and your country. It is one zip with several files.
2. Turn the phone off, hold **Volume down + Home + Power**, then press **Volume up**.
3. In Odin choose the file that starts with `CODE_` for **PDA** (or **AP**), `MODEM_` for **Phone** (or **CP**) and `CSC_` for **CSC**.
   Do not turn "Re-Partition" on.
4. Click **Start** and wait for **PASS**. The first start takes some minutes.

Odin does not touch the EFS area. If your IMEI is gone anyway, do not flash more things: open an issue, without the IMEI in it.
