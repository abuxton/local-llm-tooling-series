# modules

Local Terraform modules worked on with the local model. Create one with
`make module NAME=<name>` (copies `templates/module`), then
`make agent DIR=modules/<name>` and `make tf-check DIR=modules/<name>`.
