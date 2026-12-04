# Database backup and restore

The TradePost API keeps its data in Postgres (StatefulSet `tradepost-postgres`,
pod `tradepost-postgres-0` in namespace `tradepost`). Backups run `pg_dump`
inside the pod through `kubectl exec`,
gzip the plain-SQL dump on the operator machine, and write a timestamped file.
No credentials are stored in the scripts: the pod uses local/peer auth, or you
export `PGPASSWORD` for the remote session before running them.

## Backup

```sh
cd server
./deploy/backup/backup.sh
# or from the repository root:
make db-backup
```

Defaults: `NAMESPACE=tradepost`, `POD=tradepost-postgres-0`,
`DB_NAME=tradepost`, `DB_USER=tradepost`, `BACKUP_DIR=./backups`. Set
`CONTAINER` if the Postgres container is not the pod's default. The output name
is `<db>-YYYYmmdd-HHMMSS.sql.gz`.

For another stack, override the pod and database names (not the defaults
themselves):

```sh
NAMESPACE=other-ns POD=other-postgres-0 DB_NAME=other_db DB_USER=postgres \
  ./deploy/backup/backup.sh
```

The dump uses `--clean --if-exists`, so it can be replayed over an existing
database. It includes the schema and data but not ownership or privileges.

## Verify

A backup is only useful if it is readable and complete:

```sh
gzip -t backups/tradepost-20260101-031500.sql.gz
gunzip -c backups/tradepost-20260101-031500.sql.gz | head -n 5
gunzip -c backups/tradepost-20260101-031500.sql.gz | tail -n 5
```

Check the file is not empty, `gzip -t` succeeds, and the tail contains the
Postgres dump completion marker. Periodically restore the newest dump into a
throwaway database.

## Restore

Restoring replaces objects in the target database and is destructive.

```sh
cd server
CONFIRM=yes ./deploy/backup/restore.sh backups/tradepost-20260101-031500.sql.gz
# or from the repository root:
make db-restore BACKUP_FILE=backups/tradepost-20260101-031500.sql.gz
```

The restore uses the same defaults (`POD=tradepost-postgres-0`). To target a
different stack or a scratch database, override them explicitly:

```sh
CONFIRM=yes NAMESPACE=other-ns POD=other-postgres-0 DB_NAME=scratch_db DB_USER=postgres \
  ./deploy/backup/restore.sh backups/tradepost-20260101-031500.sql.gz
```

The script refuses to run without `CONFIRM=yes`, validates the gzip archive,
streams plain SQL into `psql -v ON_ERROR_STOP=1`, and aborts on the first error.
Stop the API Deployment or set `TRADEPOST_WORKER=0` first so no ingest writes
race the restore, then scale it back up afterwards.

## Scheduled backups

`deploy/backup/cronjob.yaml` is a sample daily backup at 03:15 UTC. It creates a
ServiceAccount, a namespaced Role allowing `pods/exec` on
`tradepost-postgres-0`, a 20Gi
PVC, and a CronJob that keeps the newest 7 dumps (7-day retention). Adjust the
namespace, pod name, storage class and image for your cluster before applying:

```sh
kubectl apply -f deploy/backup/cronjob.yaml
kubectl -n tradepost get cronjobs,pvc
kubectl -n tradepost create job --from=cronjob/tradepost-backup backup-manual
```

Copy dumps off the cluster PVC as well; a PVC is not an off-site backup.

## Rollback

1. Stop the API/worker so no new writes land:
   `kubectl -n tradepost scale deploy/tradepost --replicas=0`.
2. Restore the last known-good dump with `restore.sh` or `make db-restore`.
3. Scale the API back up: `kubectl -n tradepost scale deploy/tradepost --replicas=1`.
4. Check `GET /healthz`, `GET /v1/meta` and `GET /v1/admin/jobs?limit=5`
   (with `TRADEPOST_ADMIN_TOKEN`) before reopening traffic.

If the restore itself was wrong, repeat step 1, restore an earlier dump, and
verify again. The schema migrations are idempotent and run at startup, so a
dump from the same release needs no extra migration step.
