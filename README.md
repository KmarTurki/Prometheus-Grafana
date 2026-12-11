# TP6 — Observer son cluster avec Prometheus et Grafana

**Module :** DevOps 2 (ECUE733) · **Travail :** individuel, en classe (à terminer chez vous si besoin)

Au TP5, vous avez **déployé** le site des cours sur Kubernetes. `kubectl get pods` vous dit si un pod
est `Running`… mais pas ce qu'il consomme, ni comment il se comporte dans le temps, ni ce qui s'est
passé il y a dix minutes pendant que vous ne regardiez pas.

Dans ce TP, vous installez la **stack de monitoring** vue en cours, *kube-prometheus-stack*, dans
votre minikube, et vous regardez vivre votre application :

- **Prometheus** collecte des métriques (CPU, mémoire, état des pods…) toutes les 30 secondes et les
  stocke dans sa base de séries temporelles ;
- **Grafana** les affiche dans des tableaux de bord (*dashboards*) ;
- vous provoquez une charge et des pannes, et vous les **voyez** sur les courbes.

```
 minikube
 ┌───────────────────────────────────────────────────────────────────┐
 │ ns cours : front ×2, strapi, postgres-0      (l'application du TP5)│
 │        ▲ CPU / mémoire de chaque conteneur  (cAdvisor, dans le kubelet)
 │        │ état des objets : réplicas, redémarrages (kube-state-metrics)
 │        │                                                          │
 │ ns monitoring :                                                   │
 │   Prometheus ── va chercher (scrape) toutes les 30 s ──► stocke   │
 │        ▲ requêtes PromQL                                          │
 │   Grafana ── dashboards ◄──────── vous (port-forward, port 3001)  │
 └───────────────────────────────────────────────────────────────────┘
```

> **La règle à retenir : les composants exposent, Prometheus collecte et stocke, Grafana affiche.**
>
> | Ce que vous faisiez au TP5          | TP6                                                    |
> |-------------------------------------|--------------------------------------------------------|
> | `kubectl get pods` : l'état *maintenant* | Un historique : chaque valeur est gardée et datée |
> | `kubectl describe pod` après coup   | Une courbe qui montre *quand* et *combien*             |
> | Vous allez voir                     | Prometheus va voir pour vous, toutes les 30 s          |

## Objectifs

À la fin du TP, vous saurez :

1. installer une application packagée avec **Helm** (un *chart*) ;
2. lire les **cibles** de Prometheus et écrire des requêtes **PromQL** simples ;
3. utiliser un **dashboard Grafana** et créer votre propre panneau ;
4. relier une action sur le cluster (charge, panne) à une **courbe**.

## Prérequis

- Un **compte GitHub**, connecté dans votre navigateur.
- `git`, **minikube** et **kubectl** (déjà utilisés au TP5) : `minikube version`, `kubectl version --client`.
- **Helm** (nouveau) :
  - Windows : `winget install Helm.Helm` (puis rouvrez Git Bash) ;
  - macOS : `brew install helm` ;
  - Linux : `curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash`.

  Vérifiez avec `helm version` (une version 3 ou 4 convient).
- **Un poste avec 8 Go de RAM au moins : minikube en prendra 6 Go.** La stack de monitoring est
  gourmande. Arrêtez les stacks des TP précédents (`docker compose down` dans leurs dossiers) et
  fermez les applications inutiles.
- Sous Windows, lancez toutes les commandes et `scripts/charge.sh` depuis **Git Bash**.
- Node.js et Docker ne sont **pas** nécessaires sur votre poste.

## Structure du dépôt

```
.
├── README.md          # cet énoncé
├── REPONSES.md        # vos réponses (à compléter)
├── k8s/               # l'application du TP5 (front, Strapi, PostgreSQL), prête à déployer
├── scripts/
│   └── charge.sh      # génère du trafic sur le site (partie 4)
└── captures/          # vos captures d'écran
```

Vous n'écrivez **aucun fichier** dans ce TP, à part `REPONSES.md` : tout se fait par des commandes,
Prometheus et Grafana.

> **Rendu.** Répondez aux questions dans `REPONSES.md` au fil de l'eau et rangez les captures dans
> `captures/`. Un seul commit à la fin (partie 5) suffit.

---

## Partie 0 — Mise en route

1. **Forkez** ce dépôt (bouton *Fork*), en gardant le nom `devops2-tp6`, puis clonez votre fork :

   ```bash
   git clone <url-de-votre-fork> tp6 && cd tp6
   ```

2. Démarrez minikube avec **6 Go** de mémoire :

   ```bash
   minikube start --cpus 2 --memory 6g
   ```

   > **⚠ Docker Desktop (Windows, macOS) refuse les 6 Go ?** Si minikube s'arrête avec un message du
   > type *Docker Desktop has only … MB memory*, c'est Docker Desktop qui limite la mémoire
   > (souvent la moitié de la RAM du poste). Augmentez cette limite :
   > - **macOS** : Docker Desktop → **Settings → Resources → Memory** : 6,5 Go ou plus, *Apply & restart* ;
   > - **Windows (WSL2)** : créez ou complétez `%UserProfile%\.wslconfig` avec
   >   ```
   >   [wsl2]
   >   memory=7GB
   >   ```
   >   puis `wsl --shutdown` dans PowerShell, et relancez Docker Desktop.
   >
   > **Impossible sur votre poste ?** Le TP fonctionne aussi avec moins de mémoire et un seul pod du
   > front : `minikube start --cpus 2 --memory 4500`, puis, après la partie 0,
   > `kubectl -n cours scale deploy/front --replicas=1`. Partout où l'énoncé attend **2** pods du
   > front, vous en verrez **1**. Signalez-le dans `REPONSES.md`.

   > **⚠ Vous avez gardé le minikube du TP5 ?** Un minikube **déjà créé** garde la mémoire de sa
   > création (4 Go au TP5) : `--memory 6g` est alors ignoré, avec un simple avertissement.
   > Vérifiez la mémoire réservée à minikube, en Mo :
   >
   > ```bash
   > minikube profile list -o json | grep -o '"Memory":[0-9]*'
   > ```
   >
   > Si la valeur est inférieure à `6144` (par exemple `4096` au TP5), recréez-le (cela efface l'application du TP5 et Argo CD,
   > qui ne servent plus) :
   >
   > ```bash
   > minikube delete
   > minikube start --cpus 2 --memory 6g
   > ```
   >
   > Vous devez lire `"Memory":6144`. (`kubectl describe node` ne convient pas pour ce contrôle :
   > avec le driver Docker, il affiche la mémoire de votre poste, pas celle de minikube.)

3. Déployez l'application (les manifests sont ceux de la fin du TP5) :

   ```bash
   kubectl apply -k k8s/
   kubectl -n cours get pods -w        # Ctrl+C pour quitter
   ```

   Comme au TP5, Strapi redémarre peut-être une ou deux fois en attendant PostgreSQL.

   > ✅ **Vérifiez :** les 4 pods (`front` ×2, `strapi`, `postgres-0`) sont `1/1 Running`. Dans un
   > second terminal, `kubectl -n cours port-forward svc/front 3000:3000`, puis
   > http://localhost:3000 affiche les 6 cours. Gardez ce port-forward ouvert ou arrêtez-le, au
   > choix : il ne sert plus.

## Partie 1 — Installer la stack de monitoring

La stack compte une dizaine de composants et des centaines d'objets Kubernetes. Personne ne les
écrit à la main : on installe un **chart Helm**, un paquet de manifests prêts à l'emploi et
paramétrables. Une installation d'un chart, sous un nom, s'appelle une **release**.

1. Installez la stack (ce sont les commandes du cours) :

   ```bash
   helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
   helm repo update
   helm install monitoring prometheus-community/kube-prometheus-stack \
     -n monitoring --create-namespace
   ```

   - `helm repo add` : déclare le dépôt de charts de la communauté Prometheus, sous le nom
     `prometheus-community` ;
   - `helm repo update` : télécharge la liste à jour des charts et de leurs versions ;
   - `helm install monitoring …` : installe le chart `kube-prometheus-stack` sous le nom de release
     **`monitoring`** — ce nom préfixe tous les objets créés (`monitoring-grafana`…) ;
   - `-n monitoring --create-namespace` : dans un namespace `monitoring`, créé au passage.

   Ce TP a été testé avec **kube-prometheus-stack 96.2.1**. Une version plus récente doit
   fonctionner aussi ; en cas de souci, voir les *Pièges fréquents*.

2. Regardez les pods démarrer (2 à 5 minutes, le temps de télécharger les images) :

   ```bash
   kubectl -n monitoring get pods -w   # Ctrl+C pour quitter
   ```

   | Pod (préfixe)                                         | Rôle                                                                 |
   |-------------------------------------------------------|----------------------------------------------------------------------|
   | `monitoring-prometheus-node-exporter-…`               | **expose** les métriques de la machine (le nœud minikube) : CPU, RAM, disque |
   | *(aucun pod : intégré au kubelet)*                    | **cAdvisor** expose le CPU et la mémoire de chaque conteneur         |
   | `monitoring-kube-state-metrics-…`                     | **expose** l'état des objets Kubernetes : réplicas voulus/disponibles, redémarrages… |
   | `prometheus-monitoring-kube-prometheus-prometheus-0`  | **collecte** (scrape) toutes ces métriques toutes les 30 s et les stocke |
   | `monitoring-grafana-…`                                | **affiche** les métriques dans des dashboards                        |
   | `alertmanager-monitoring-kube-prometheus-alertmanager-0` | achemine les alertes (mail, Slack…) — pas utilisé dans ce TP      |
   | `monitoring-kube-prometheus-operator-…`               | configure Prometheus à partir d'objets Kubernetes (qui scraper, quelles règles) |

   > ✅ **Vérifiez :**
   > - tous les pods de `monitoring` sont `Running`, avec tous leurs conteneurs prêts (`2/2`, `3/3`…) ;
   > - `helm list -n monitoring` affiche la release `monitoring` en statut `deployed`.
   >
   > Capture de `kubectl -n monitoring get pods` : `captures/stack-pods.png`.

➡️ Répondez à **Q1 à Q3**.

## Partie 2 — Prometheus et PromQL

1. Ouvrez l'interface de Prometheus :

   ```bash
   kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
   ```

   puis http://localhost:9090.

2. **Les cibles.** Menu **Status → Target health**. Chaque ligne est une **cible** (*target*) : une
   adresse que Prometheus vient interroger toutes les 30 s pour y lire des métriques. Repérez
   `node-exporter`, `kube-state-metrics`, `kubelet` (qui porte cAdvisor), et Prometheus lui-même.

   > Trois cibles du *plan de contrôle* (`kube-etcd`, `kube-scheduler`, `kube-controller-manager`)
   > sont **DOWN** dans minikube : ces composants n'écoutent que sur la machine elle-même, et
   > Prometheus ne peut pas les joindre. C'est normal ici, et sans effet sur le TP.

   > ✅ **Vérifiez :** `node-exporter`, `kube-state-metrics` et `kubelet` sont **UP**.
   > Capture : `captures/prometheus-targets.png`.

3. **Requêtes PromQL.** Revenez sur **Query**. Tapez chaque requête, cliquez sur **Execute**, et
   regardez l'onglet **Table** puis l'onglet **Graph**.

   a. Qui répond ?

   ```
   up
   ```

   - une **série** par cible, avec des étiquettes (*labels*) `{job="…", instance="…"}` ;
   - valeur `1` : la dernière collecte a réussi ; `0` : la cible n'a pas répondu.

   b. La mémoire de vos pods :

   ```
   container_memory_working_set_bytes{namespace="cours", container!=""}
   ```

   - le **sélecteur** `{…}` filtre sur les labels : seulement le namespace `cours` ;
   - `container!=""` : un filtre sur un label vide — à quoi sert-il ? (voir Q7) ;
   - c'est une **gauge** : une valeur qui monte et descend (ici, des octets). Onglet *Graph* :
     une courbe par conteneur.

   > Capture de l'onglet *Graph* de cette requête : `captures/promql-memoire.png`.

   c. Le CPU de vos pods :

   ```
   sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="cours", container!=""}[2m]))
   ```

   - `container_cpu_usage_seconds_total` est un **counter** : le total de secondes CPU consommées
     depuis le démarrage, qui ne fait que monter. Essayez-la seule : peu lisible ;
   - `rate(…[2m])` : la **vitesse** de montée, en moyenne sur les 2 dernières minutes, soit des
     secondes CPU par seconde : des **cœurs** (`0.25` = un quart de cœur) ;
   - `sum by (pod)` : additionne les conteneurs d'un même pod, une courbe par pod.

   d. Les redémarrages :

   ```
   kube_pod_container_status_restarts_total{namespace="cours"}
   ```

   - une métrique de **kube-state-metrics** (préfixe `kube_`) : elle décrit l'**état des objets**
     Kubernetes, pas leur consommation. Retrouvez-vous les redémarrages de Strapi de la partie 0 ?

   e. Les pods prêts du front :

   ```
   kube_deployment_status_replicas_available{namespace="cours", deployment="front"}
   ```

   - le nombre de pods **disponibles** du Deployment `front` : `2`, comme demandé dans `k8s/front.yaml`.
     Elle resservira en partie 3.

➡️ Répondez à **Q4 à Q7**.

## Partie 3 — Grafana

1. Ouvrez Grafana. Le port 3000 de votre poste est peut-être occupé par le front : on utilise
   **3001**.

   ```bash
   kubectl -n monitoring port-forward svc/monitoring-grafana 3001:80
   ```

   Le mot de passe de l'utilisateur `admin` est tiré au hasard à l'installation et rangé dans un
   Secret :

   ```bash
   kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d ; echo
   ```

   Ouvrez http://localhost:3001 et connectez-vous en `admin` avec ce mot de passe.

2. **Un dashboard fourni.** Menu **Dashboards**, ouvrez
   **Kubernetes / Compute Resources / Namespace (Pods)**. En haut, choisissez
   `namespace` = **`cours`**.

   - chaque panneau est une requête PromQL, comme celles de la partie 2 : survolez un titre de
     panneau, menu **⋮ → Edit** pour voir la sienne (puis revenez sans enregistrer) ;
   - repérez le CPU et la mémoire de chaque pod, et les valeurs `requests` / `limits` écrites dans
     `k8s/*.yaml`.

   > ✅ **Vérifiez :** les courbes de `front-…` (×2), `strapi-…` et `postgres-0` sont visibles.
   > Capture : `captures/grafana-namespace-cours.png`.

3. **La machine.** Ouvrez **Node Exporter / Nodes** : CPU, mémoire, disque et réseau du nœud
   minikube. Quelle mémoire totale le dashboard affiche-t-il ? Pourquoi n'est-ce pas 6 Go ?

   > Avec le driver Docker, minikube est un conteneur : node-exporter y voit la mémoire de la
   > **machine qui l'héberge** (votre poste sous Linux, la machine virtuelle de Docker Desktop sous
   > Windows et macOS). Les 6 Go sont une **limite** imposée au conteneur, pas une barrette de RAM.

4. **Votre panneau.** Créez un dashboard à vous :
   - **Dashboards → New → New dashboard → Add visualization**, data source **Prometheus** ;
   - dans l'éditeur de requête, passez de **Builder** à **Code**, collez :

     ```
     kube_deployment_status_replicas_available{namespace="cours", deployment="front"}
     ```

     puis **Run queries** ;
   - à droite, *Title* : `Pods prêts du front` ;
   - **Save dashboard**, nom : `TP6`.

   > ✅ **Vérifiez :** le panneau affiche une ligne à **2**.
   > Capture : `captures/grafana-panneau.png`.

➡️ Répondez à **Q8 et Q9**.

## Partie 4 — Observer

Gardez Grafana ouvert. En haut à droite de chaque dashboard, réglez la plage de temps sur
**Last 15 minutes** et le rafraîchissement automatique sur **10s**.

1. **Une charge.** Ouvrez **Kubernetes / Compute Resources / Namespace (Pods)** (`namespace` =
   `cours`), puis, dans un terminal :

   ```bash
   scripts/charge.sh
   ```

   Le script lance un pod `charge` qui demande la page d'accueil du front en boucle, depuis
   l'intérieur du cluster. Laissez-le tourner **3 à 4 minutes** en regardant les courbes CPU.

   > ✅ **Vérifiez :** la courbe CPU des pods `front-…` monte nettement — et celle de `strapi-…`
   > aussi (voir Q10). Capture : `captures/grafana-charge.png`.

   Arrêtez avec **Ctrl+C** : le pod `charge` est supprimé, les courbes redescendent en 1 à 2 minutes.

2. **Un pod tombe.** Supprimez un pod du front :

   ```bash
   kubectl -n cours get pods
   kubectl -n cours delete pod <un-pod-front>     # nom lu dans « get pods »
   ```

   > ✅ **Vérifiez :** après une à deux minutes, dans le dashboard, la courbe de l'ancien pod s'arrête
   > et une **nouvelle** courbe démarre, sous un nouveau nom (voir Q12).

3. **Le service tombe.** Ouvrez votre dashboard **TP6**, puis :

   ```bash
   kubectl -n cours scale deploy/front --replicas=0
   ```

   Attendez 1 à 2 minutes : le panneau *Pods prêts du front* descend à **0** (le site ne répond
   plus). Remettez le service en route :

   ```bash
   kubectl -n cours scale deploy/front --replicas=2
   ```

   > ✅ **Vérifiez :** le panneau remonte à **2**. On voit après coup **quand** et **combien de
   > temps** le site a été indisponible. Capture : `captures/grafana-scale.png`.

➡️ Répondez à **Q10 à Q12**.

## Partie 5 — Synthèse

➡️ Répondez à **Q13**.

Pour finir, commitez vos réponses et vos captures :

```bash
git add REPONSES.md captures/
git commit -m "Ajoute les réponses et les captures du TP6"
git push
```

---

## Livrables

Sur votre fork, branche `main` :

1. `REPONSES.md` complété ;
2. un dossier `captures/` contenant :
   - `captures/stack-pods.png` (partie 1) ;
   - `captures/prometheus-targets.png` et `captures/promql-memoire.png` (partie 2) ;
   - `captures/grafana-namespace-cours.png` et `captures/grafana-panneau.png` (partie 3) ;
   - `captures/grafana-charge.png` et `captures/grafana-scale.png` (partie 4).

## Pièges fréquents

- **Pods en `Pending`, ou `OOMKilled` / redémarrages en boucle** : minikube manque de mémoire.
  Vérifiez `minikube profile list -o json | grep -o '"Memory":[0-9]*'` (partie 0, attendu `6144`) ; si la valeur est inférieure,
  `minikube delete` puis `minikube start --cpus 2 --memory 6g`, puis reprenez à la partie 0 :
  redéployez l'application et réinstallez la stack (partie 1). Fermez les
  applications gourmandes et les stacks Compose des TP précédents.
- **`unable to listen on port 3000`** (ou 3001, 9090) : un autre programme utilise déjà ce port —
  souvent un port-forward resté ouvert dans un autre terminal, ou une stack d'un TP précédent
  (`docker ps`). Arrêtez-le, ou changez le port **local** (le premier nombre), par exemple
  `kubectl -n monitoring port-forward svc/monitoring-grafana 3002:80` puis http://localhost:3002.
- **`Error: INSTALLATION FAILED: cannot re-use a name that is still in use`** : la stack est déjà
  installée. Gardez-la (`helm list -n monitoring`), ou repartez de zéro :
  `helm uninstall monitoring -n monitoring`, puis relancez `helm install`.
- **Un dashboard Grafana vide (`No data`)** : vérifiez le sélecteur `namespace` (= `cours`), la
  plage de temps (*Last 15 minutes*), et, pour votre panneau, que la data source est bien
  *Prometheus*. Juste après l'installation, attendez 2 minutes que les premières valeurs arrivent.
- **Les courbes réagissent en retard** : c'est normal. Prometheus collecte toutes les 30 s, et
  `rate(…[2m])` fait une moyenne sur 2 minutes. Comptez 1 à 2 minutes (voir Q11).
- **Le port-forward s'arrête** (`lost connection to pod`) : le pod visé a été remplacé ; relancez
  la commande.
- **Avec une version plus récente du chart, un nom de Service ou de dashboard diffère de
  l'énoncé** : installez la version testée :
  `helm uninstall monitoring -n monitoring`, puis
  `helm install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace --version 96.2.1`.
- **`scripts/charge.sh: Permission denied`** : lancez-le avec `bash scripts/charge.sh`.
- **Sous Windows, `$'\r': command not found` en lançant le script** : le dépôt a été cloné avec des
  fins de ligne Windows. Le fichier `.gitattributes` l'évite ; si besoin, re-clonez le dépôt.

## Commandes utiles

```bash
kubectl -n cours get pods                                   # l'application
kubectl -n monitoring get pods                              # la stack de monitoring
kubectl -n cours port-forward svc/front 3000:3000           # le site : http://localhost:3000
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090   # Prometheus : http://localhost:9090
kubectl -n monitoring port-forward svc/monitoring-grafana 3001:80                         # Grafana : http://localhost:3001
kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d ; echo   # mot de passe admin
helm list -n monitoring                                     # la release installée
helm uninstall monitoring -n monitoring                     # désinstaller la stack
minikube stop                                               # tout arrêter (rien n'est perdu)
minikube start                                              # tout relancer
minikube delete                                             # tout effacer pour recommencer à zéro
```
