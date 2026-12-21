# Alix — document de transfert de contexte

Ce document décrit l’état observé dans le dépôt. Les indications sont qualifiées ainsi :

- **Confirmé** : visible dans un fichier source, une configuration ou un document du dépôt.
- **Déclaré** : indiqué par le README, sans validation indépendante du matériel.
- **À confirmer** : déduction ou proposition qui demande une décision du mainteneur.

## 1. Objectif général

**Confirmé — volet matériel :** le README présente Alix-32 comme la continuation d’un ordinateur monocarte (SBC) 6809 nommé RedBoard-1. Le projet vise une carte expérimentale utilisant notamment un GAL 22V10 pour le décodage d’adresses, un 6809, de la RAM, une ROM, des UART et des connecteurs d’extension. Le nom est développé dans le README comme « Appareil Léger d’Informatique eXpérimentale ».

**Confirmé — volet logiciel :** le dépôt contient un moniteur 6809 en assembleur, Coco BASIC et l’application macOS **Alix32Emulator**, destinée à exécuter des firmwares 6809 avec une console terminal et des outils d’inspection.

**Déclaré :** le [README.md](README.md) indique que l’émulateur est basé sur des cœurs C++ 6809/6502 et SwiftTerm. Dans le chemin actif de l’application inspecté, le pont instancie le MC6809 ; le dépôt contient aussi des sources 6502, mais leur utilisation par l’application n’est pas établie.

## 2. Fonctionnalités présentes

### Émulateur macOS

Confirmé dans `Alix32Emulator/Alix32Emulator/` :

- Sélection d’un profil matériel et d’un firmware.
- Exécution continue, pause, remise à zéro et pas-à-pas du MC6809.
- Terminal SwiftTerm configuré en 80 × 24, avec sélection de thèmes.
- Fenêtres **Registers**, **Disassemble**, **Memory**, MC6821 et espion série MC6850.
- Menus macOS **CPU**, **Boards**, **Firmware**, **Components** et **Theme**. Boards liste les profils et coche le matériel actif ; Firmware liste les firmwares et coche celui chargé ; Components est construit à partir des composants du profil sélectionné ; Theme partage la sélection avec le terminal.
- L’inspecteur mémoire affiche 256 octets par page et permet l’édition des octets.
- Le désassembleur affiche les instructions décodées par pages de 256 octets, suit la valeur du PC pour l’actualisation et propose un raccourci vers le PC.
- La vue MC6821 expose les directions, entrées et sorties des ports A et B et permet de modifier les broches en entrée.
- La vue MC6850 affiche les octets émis et reçus avec leurs représentations ASCII, hexadécimale et décimale.
- Un timer logiciel activable de 60 Hz peut produire une interruption NMI, IRQ ou FIRQ.

Les firmwares déclarés par `Firmware.swift` sont `Alix32Mon`, `CocoBasic`, `EKMonitorGMon` et `EK6809Monitor`. Les binaires correspondants se trouvent dans `Alix32Emulator/Alix32Emulator/Firmwares/`.

### Profils matériels actuels

`HardwareConfiguration/Hardware.json` contient trois profils :

- **Alix-32** : RAM 32 KB à `$0000`, ROM Cartridge 4 KB à `$8000` (`usage: "Cartridge"`), MC6850 à `$BC00` et `$BC10`, MC6821 à `$BC20`, ROM 16 KB Bootloader à `$C000`.
- **Grant'SBC** : RAM 32 KB à `$0000`, MC6850 à `$A000`, ROM 16 KB Bootloader à `$C000`.
- **ReadBoard-1** : RAM 32 KB à `$0000`, MC6850 à `$D000`, MC6821 à `$D004`, ROM 8 KB Bootloader à `$E000`.

Le menu Components conserve l’ordre déclaré dans chaque tableau `devices`.

### Autres composants du dépôt

- **Alix32Mon** : source assembleur, binaire, liste et texte associés. Le journal de changements de `Alix32Mon.asm` mentionne une interface terminal VT100 ainsi que les commandes DUMP et DISASM.
- **CocoBasic** : source assembleur et binaire. Le README la décrit comme une version de Microsoft Color BASIC provenant du projet Grant’s 6-chip 6809.
- **PLD** : sources et artefacts pour le GAL 22V10 de décodage (`PLD-22V10/`) et le GAL 16V8 du chip-select de cartouche (`PLD-16V8/`).
- **VT100Terminal** : application macOS séparée de l’émulateur, pour terminal série, avec gestion des ports `/dev/cu.*`, débit, parité et fenêtre Spy.

## 3. Architecture technique

```text
Alix32EmulatorApp (SwiftUI)
  ├─ menus et scènes de fenêtres (CPU, Components, Theme)
  ├─ ContentView : sélection du matériel/firmware, terminal, exécution
  └─ EmulatorController (@Observable)
       ├─ registres, timer, firmware, mémoire, état des périphériques
       ├─ SwiftTerm via AlixTerminalView (NSViewRepresentable)
       └─ USIMBridge (Objective-C++)
            ├─ Alix6809 dérivé du cœur mc6809
            ├─ périphériques mémoire mappés
            └─ RAM, ROM, ACIA MC6850 et PIA MC6821
```

Le contrôleur Swift charge `Hardware.json`, valide les profils, convertit les composants en dictionnaires compatibles avec le pont, puis demande à `USIMBridge` de créer et d’attacher les périphériques au bus mémoire. Le pont expose les registres, les accès mémoire, le pas d’exécution, les entrées/sorties PIA et les octets série.

Dans `USIMBridge.mm`, l’ACIA active est une classe simplifiée `AlixSerialDevice` : elle utilise une file de réception et transmet immédiatement les octets écrits dans son registre de données au délégué Swift. Les sources `USim/mc6850.cpp` et `.h` existent également, mais le pont observé utilise sa propre classe.

Les composants RAM, ROM, MC6850 et MC6821 sont créés en collections ; les profils peuvent donc contenir plusieurs instances de ces types. Les plages doivent rester non chevauchantes selon la validation Swift.

## 4. Langages et technologies

| Technologie | Utilisation constatée |
|---|---|
| Swift 5 (mode cible Xcode) | Application macOS, modèles, vues SwiftUI, contrôleur |
| SwiftUI / AppKit | Menus, fenêtres, UI macOS, couleurs et intégration de vues |
| SwiftTerm | Rendu du terminal dans l’émulateur et l’application VT100Terminal |
| Objective-C++ | Pont `USIMBridge.mm` entre Swift et les cœurs C++ |
| C++20 (`gnu++20` dans la cible) | Cœurs CPU, bus et périphériques simulés |
| Assembleur Motorola 6809 | Moniteur Alix32Mon et Coco BASIC |
| PLD/équations booléennes | Décodage d’adresses et chip-select des GAL |
| JSON | Profils matériels (`Hardware.json`) |
| Xcode / Swift Package Manager | Projets macOS et dépendance locale SwiftTerm |

La cible de l’application dans `Alix32Emulator.xcodeproj/project.pbxproj` déclare macOS 14.6, Swift 5.0, ARC Objective-C et C++20. Le projet référence le package SwiftTerm local par `SwiftTerm/Package.swift`. Le manifeste de ce package déclare Swift tools 6.2 ; cela ne signifie pas que la cible de l’application est compilée en mode Swift 6.

## 5. Organisation des dossiers

```text
README.md                         Présentation et spécifications matérielles
Alix32Emulator/
  Alix32Emulator.xcodeproj/       Projet macOS Xcode
  Alix32Emulator/
    Emulator/                     Contrôleur, firmware, profils de type, désassembleur
    HardwareConfiguration/        Modèle/validation et Hardware.json
    Terminal/                     Vue SwiftTerm et thèmes
    Views/                        Mémoire, registres, PIA, série, désassemblage
    Components/                   Implémentation MC6821
    USim/                         Cœurs C++, périphériques et pont Objective-C++
    Firmwares/                    Binaires intégrés à l’application
    Assets.xcassets/              Icônes et images
  SwiftTerm/                      Package SwiftTerm local et artefacts de build
Alix32Mon/                        Moniteur 6809, résultats d’assemblage
CocoBasic/                        Coco BASIC et résultats d’assemblage
PLD-16V8/                         Décodage de la cartouche
PLD-22V10/                        Logique de décodage de la carte
Docs/                             Datasheets et documents 6809/6809 périphériques
VT100Terminal/
  VT100Terminal.xcodeproj/        Projet terminal série séparé
  VT100Terminal/                 UI, gestion série, contrôleur et fenêtre Spy
  SwiftTerm/                      Autre copie locale du package SwiftTerm
```

Les dossiers SwiftTerm apparaissent dans les deux projets ; le dépôt ne confirme pas qu’ils sont synchronisés entre eux. Vérifier les deux copies avant d’y apporter une modification.

## 6. Décisions techniques importantes observées

- `HardwareDeviceConfiguration` a des champs `name`, `type`, `address`, `size?` et `usage?`. L’adresse est une chaîne hexadécimale `0x…`.
- Les types connus sont RAM, ROM, MC6850 et MC6821. Un type inconnu est représenté comme `.unknown`; la validation l’ignore, il n’est pas transmis au pont et son item de menu est désactivé.
- Les tailles RAM/ROM doivent être une puissance de deux, alignées sur leur taille et dans l’espace d’adresses 16 bits. Le MC6850 est aligné sur 2 octets, le MC6821 sur 4 octets. Les plages chevauchantes sont refusées.
- `usage` est décodé en `HardwareDeviceUsage`, une enum Codable avec les valeurs `"Undefined"`, `"Bootloader"`, `"Terminal"` et `"Cartridge"`. La clé est obligatoire pour chaque ROM et MC6850 ; elle reste optionnelle pour les autres composants, où son absence équivaut à `.undefined`. Une valeur inconnue fait échouer le décodage.
- `.undefined` n'a pas d'effet spécifique. `.bootloader` et `.cartridge` ne sont valides que pour une ROM ; `.terminal` ne l'est que pour un MC6850. Un profil peut déclarer au plus une ROM Bootloader et au plus un MC6850 Terminal. Le MC6850 Terminal est facultatif.
- La ROM marquée `"Bootloader"` reçoit le firmware sélectionné. S'il n'y en a pas, la première ROM `"Undefined"` est utilisée en compatibilité ; une ROM `"Cartridge"` n'est jamais choisie comme fallback. Sans ROM Bootloader ou Undefined, le profil n'a pas de ROM cible pour le firmware.
- La taille du firmware est vérifiée contre chacune des ROM Bootloader ciblées avant chargement. `usage: "Cartridge"` existe dans le profil Alix-32, mais aucune logique observée ne charge actuellement un binaire de cartouche dans cette ROM.
- Les données tapées dans le terminal sont envoyées uniquement au MC6850 marqué `"Terminal"`. Si aucun MC6850 n'a cet usage, elles ne sont pas envoyées au matériel. Seules les émissions de cette ACIA alimentent le terminal VT100 intégré ; chaque MC6850 conserve son propre modèle Spy.
- `readBytesAtAddress` évite une lecture destructive des registres MC6850 en substituant zéro aux adresses série lors des inspections/désassemblages. L’éditeur mémoire ne transmet pas les écritures vers les registres ACIA.
- Le timer est un périphérique logiciel actif dans le pont : le code le configure sur la base de 1 MHz et 60 Hz. Il ne s’agit pas de l’émulation du PTM 6840 mentionné dans la description de la carte.
- Le menu de thèmes et le sélecteur de la fenêtre principale partagent le même état SwiftUI.

## 7. Fonctionnalités en cours ou état de développement

- **Déclaré dans le README :** le projet est « Work in progress » et des commandes terminal VT-52 sont indiquées comme étant en cours.
- **Déclaré dans le journal d’`Alix32Mon.asm` :** au 20 décembre 2026, l’interface VT100 et les commandes DUMP/DISASM ont été ajoutées.
- **Confirmé dans le code actuel :** l’émulateur propose des fenêtres d’inspection dédiées et des profils matériels multiples. Le dépôt ne contient pas, dans les fichiers examinés, de roadmap formelle qui indique la prochaine fonctionnalité à développer.
- **À confirmer :** l’écart entre le README (VT-52 en cours) et le journal assembleur (VT100 ajouté) peut venir d’une documentation non actualisée ou de différences entre versions/profils.

## 8. Problèmes connus et limites observables

- **Validation de build non concluante dans l’environnement de travail :** une tentative précédente d’`xcodebuild` s’est arrêtée pendant la résolution SwiftPM, avec des erreurs `git config --get remote.origin.url` sur les caches locaux. Le code source n’a donc pas été validé par un build complet lors de cette tentative. Cela ne démontre pas un défaut du code.
- Aucun dossier de tests dédié à l’application Alix32Emulator n’a été trouvé sous `Alix32Emulator/Alix32Emulator/`. Le package SwiftTerm contient ses propres tests, mais ils ne constituent pas une suite de tests de l’émulateur.
- Le désassembleur Swift contient une table d’opcodes et rend les opcodes inconnus comme `FCB`; il ne faut pas présumer que toutes les instructions 6809 sont décodées.
- Le journal assembleur note encore que `LOAD` n’était pas fonctionnel à une étape antérieure et que la gestion CTRX de SETPIA restait à terminer. Vérifier le code courant avant de traiter ces notes historiques comme des bugs toujours présents.
- Le modèle Spy accumule les entrées dans des tableaux sans limite visible ; une session longue produisant beaucoup de données pourrait consommer de la mémoire.
- L’émulateur ne semble pas implémenter les options matérielles mentionnées dans le README telles que le PTM 6840, le 74HCT4060, les commutateurs DIP ou les quatre chip-select libres. Le timer logiciel 60 Hz ne les remplace pas fonctionnellement.
- Le README décrit plusieurs cartes et fonctions physiques ; il ne constitue pas à lui seul une spécification de toutes les capacités de l’émulateur.

## 9. Prochaines étapes possibles

Les points ci-dessous sont des **recommandations**, pas des engagements ou éléments confirmés de roadmap :

1. Réparer ou isoler les caches SwiftPM puis effectuer un build Xcode complet ; inventorier les targets/schemes et confirmer les dépendances.
2. Ajouter des tests ciblés pour le décodage/validation JSON, l'usage obligatoire des ROM/MC6850, la limite d'une ROM Bootloader, le fallback vers une ROM Undefined et les plages d’adresses.
3. Décider si `usage: "Cartridge"` doit permettre de choisir et charger une image cartouche ; aujourd’hui ce champ n’a pas cet effet dans le code observé.
4. Réconcilier la documentation du README, la carte physique, les profils d’émulation et les capacités firmware réellement disponibles.
5. Ajouter des tests ciblés pour le routage terminal : aucun routage clavier ou écran si aucun MC6850 n'est marqué Terminal, sinon routage uniquement vers cette ACIA. Fixer éventuellement une limite de taille pour les journaux Spy.
6. Vérifier la couverture du désassembleur 6809 et ajouter les instructions manquantes si la fenêtre doit être exhaustive.
7. Ajouter les périphériques matériels optionnels uniquement si leur émulation fait partie de l’objectif produit.

## 10. Points nécessitant une réflexion

- Quel mécanisme doit alimenter la ROM `Cartridge` (sélection de fichier, ressource intégrée, état persistant) ?
- Le partage de code entre `VT100Terminal` et `Alix32Emulator` est envisageable, mais aucune extraction de code commun n'a encore été effectuée.
- Quel niveau de fidélité CPU est attendu : vitesse d’exécution approximative par lots, horloge/cycles déterministes, ou synchronisation matérielle ?
- Les profils Grant'SBC et ReadBoard-1 sont-ils des cibles produit maintenues au même niveau que le profil Alix-32 ?
- Faut-il maintenir une seule copie SwiftTerm ou documenter explicitement la synchronisation des copies locales ?
