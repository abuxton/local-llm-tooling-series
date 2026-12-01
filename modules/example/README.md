# example

Local Terraform module scaffolded by `make module NAME=example`.

| Input | Type | Default |
| --- | --- | --- |
| `name` | string | required |
| `environment` | string | `"non-production"` |

| Output | Description |
| --- | --- |
| `id` | `<environment>-<name>` |
| `tags` | standard tag map |

Work on it with the local model and check it offline:

```sh
make agent DIR=modules/example
make tf-check DIR=modules/example
```
