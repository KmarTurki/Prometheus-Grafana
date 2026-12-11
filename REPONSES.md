# TP6 — Réponses

**Nom Prénom :**

> Répondez sous chaque question, avec vos mots. Appuyez-vous sur ce que vous avez **observé** (valeurs, captures).

## Partie 1 — La stack de monitoring

**Q1.** Listez les pods du namespace `monitoring` et donnez le rôle de chacun en une ligne (qui expose des métriques, qui les collecte, qui les affiche).

**Q2.** Pourquoi installer cette stack avec un chart Helm plutôt qu'avec des manifests écrits à la main, comme `k8s/` ? Qu'est-ce qu'une *release* ?

**Q3.** Combien de mémoire la stack de monitoring consomme-t-elle, comparée à l'application `cours` ? Indiquez comment vous l'avez mesuré (Grafana, ou `kubectl top pods -A` après `minikube addons enable metrics-server`).

## Partie 2 — Prometheus et PromQL

**Q4.** Prometheus *va chercher* les métriques (modèle *pull*). Qu'est-ce qu'une cible (*target*) ? Que signifie une série `up` qui vaut `0` ?

**Q5.** Pourquoi `container_cpu_usage_seconds_total` affichée seule est-elle peu lisible ? Que calcule `rate(...[2m])`, et quelle est son unité ici ?

**Q6.** Parmi les requêtes b à e de la partie 2, lesquelles viennent de cAdvisor (via le kubelet), lesquelles de kube-state-metrics ? Quelle différence de nature entre les deux sources ?

**Q7.** À quoi sert le filtre `container!=""` ? Retirez-le d'une requête : qu'est-ce qui change ?

## Partie 3 — Grafana

**Q8.** D'où Grafana tire-t-il ses données (*Connections → Data sources*) ? Grafana stocke-t-il lui-même les métriques ?

**Q9.** Qu'apporte un dashboard Grafana par rapport à `kubectl get pods` ou `kubectl top pods` ?

## Partie 4 — Observer

**Q10.** Pendant la charge, quels pods ont vu leur CPU monter ? Pourquoi Strapi aussi, alors que le script n'interroge que le front ?

**Q11.** Les courbes réagissent avec un décalage. D'où vient-il (pensez à l'intervalle de collecte et à la fenêtre de `rate`) ?

**Q12.** Après `kubectl delete pod` sur un pod du front, pourquoi une **nouvelle** courbe est-elle apparue au lieu que l'ancienne continue ?

## Partie 5 — Synthèse

**Q13.** Ce TP observe l'infrastructure (CPU, mémoire, pods), pas le métier du site. Que faudrait-il ajouter pour voir le nombre de pages servies ou les erreurs 500 du front ? Et pour être **prévenu** automatiquement quand le front tombe à 0 pod ? (Citez les objets ou composants concernés.)
