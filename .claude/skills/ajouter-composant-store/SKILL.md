---
name: ajouter-composant-store
description: À utiliser pour ajouter au store de mByte un comportement déclenché par ce qui arrive aux fichiers (journal d'activité, étiquetage, quota, notification, statistiques...), ou tout nouveau composant du store qui doit réagir aux créations et suppressions sans modifier le service de fichiers.
---

# Ajouter un composant au store

Un nouveau besoin transverse se traduit par **un nouveau composant branché par un listener**. Le service de fichiers n'est jamais modifié.

## Règle

`store/src/main/java/fr/jayblanc/mbyte/store/files/FileServiceBean.java` ne doit pas changer. S'il semble nécessaire de le modifier, s'arrêter et le signaler : c'est que le besoin n'est pas transverse.

## Étapes

1. **Paquet** : créer `fr.jayblanc.mbyte.store.<nom>` avec une interface `<Nom>Service` et son implémentation `<Nom>ServiceBean` (`@ApplicationScoped`). Reprendre l'en-tête de licence de `LICENSE_HEADER.txt`.

2. **Persistance**, si le composant stocke quelque chose :
   - une entité JPA dans `<nom>/entity` ; référencer un nœud par son **identifiant** (`String`), sans relation JPA vers `Node` ;
   - un **nouveau** `changeSet` à la fin de `store/src/main/resources/db/changeLog.xml`. Ne jamais modifier un `changeSet` existant.

3. **Listener** : une classe `@ApplicationScoped` avec

   ```java
   @ConsumeEvent(value = NotificationService.NOTIFICATION_TOPIC, blocking = true)
   public void onMessage(Event event) { ... }
   ```

   - `blocking = true` est obligatoire dès que le listener accède à la base.
   - Les types d'événements émis sont `file.create`, `file.remove`, `folder.create`, `folder.remove`, `folder.update`. Ignorer ceux qui ne concernent pas le composant.
   - Il n'y a **pas d'utilisateur connecté** dans un listener : ne pas appeler `AuthenticationService`.
   - Ouvrir une transaction dans le service appelé (`@Transactional`), pas dans le listener.
   - Le même événement peut être traité deux fois : le traitement doit donner le même résultat.

4. **API**, si le composant expose quelque chose : une ressource JAX-RS dans `api/resources`, annotée `@OnlyOwner`. La ressource traduit HTTP en appels au service, sans règle métier.

5. **Test** : un `@QuarkusTest` dans `store/src/test/java/.../<nom>`. Le listener s'exécute après le commit, de façon asynchrone : attendre le résultat au lieu de le vérifier immédiatement. S'inspirer de `FileServiceTest` pour les transactions.

6. **Lancer les tests** avec la skill `tester-store` :

   ```bash
   .claude/skills/tester-store/test-store.sh -Dtest=<Nom>ServiceTest
   ```

7. **Vérifier** : `git diff --stat` ne doit pas contenir `FileServiceBean.java`.

## Pourquoi ces règles

- Les événements sont publiés **après le commit** (`NotificationServiceBean`) : un listener ne voit jamais une donnée annulée, et son échec ne fait pas échouer le dépôt d'un fichier.
- Un traitement long ou qui appelle un service externe ne se fait pas dans le listener : le listener enregistre une tâche, un traitement planifié la reprend.
