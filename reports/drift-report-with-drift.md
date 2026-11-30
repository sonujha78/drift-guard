# Drift report

Generated: 2026-11-30 04:26:55Z

Names, counts and field names only. No values.

| Env | Argo sync | Health | Auto-sync | Managed | Drifted | Unmanaged |
|-----|-----------|--------|-----------|---------|---------|-----------|
| dev | Synced | Healthy | True | 3 | 0 | 0 |
| staging | Synced | Healthy | True | 3 | 0 | 0 |
| prod | OutOfSync | Healthy | False | 3 | 1 | 1 |

- **prod** `Deployment/dg-app`: field mismatch (spec.replicas)

- **prod** unmanaged: `Deployment/dg-rogue`
