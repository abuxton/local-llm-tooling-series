# __MODULE_NAME__

Local Terraform module scaffolded by `make module NAME=__MODULE_NAME__`.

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
make agent DIR=modules/__MODULE_NAME__
make tf-check DIR=modules/__MODULE_NAME__
```
