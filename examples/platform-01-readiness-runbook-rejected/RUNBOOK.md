# Runbook: checkout pods Running but not Ready

<!-- Replace every TODO. Keep the headings and their order. -->

## Prerequisites

- Access to a Kubernetes cluster with the `demo-shop` namespace
- `kubectl` configured to access the cluster
- The `checkout` deployment is in the `demo-shop` namespace

## Read-only checks

```sh
kubectl get pods -n demo-shop -l app.kubernetes.io/name=checkout
kubectl describe pod -n demo-shop -l app.kubernetes.io/name=checkout
kubectl logs -n demo-shop -l app.kubernetes.io/name=checkout --all-containers=true
kubectl rollout status deployment/checkout -n demo-shop
kubectl rollout history deployment/checkout -n demo-shop
kubectl get events -n demo-shop
```

## Expected observations

- Pods are in "Running" state but not "Ready"
- The readiness probe is failing, as indicated by the pod description
- The failure threshold for the readiness probe is set to 3
- The readiness probe path is `/healthz/ready` on port `http`
- The container port is `8080`
- The deployment has 3 replicas

## Escalation

If the issue persists after checking the above, escalate to the platform team for further investigation. The problem may be related to the application's health check implementation or network connectivity issues within the cluster.

## Rollback considerations

To rollback to a previous version of the deployment:
```sh
kubectl rollout undo deployment/checkout -n demo-shop --to-revision=1
```
REQUIRES HUMAN APPROVAL

## Uncertainties

- The specific reason why the readiness probe is failing (application logic, network issues, configuration problems)
- Whether there are any specific logs from the application that indicate the root cause of the readiness probe failure
- The exact version of the image being used and if it has known issues with readiness probes
- Whether the configMap `checkout-config` contains any values that might affect the application's ability to become ready
```