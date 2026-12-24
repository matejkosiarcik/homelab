variable "HOMELAB_REPO_ROOT" {
  default = "."
}

target "image" {
  # Intentionally invalid: callers must override this with the image directory
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context = "/intentionally-invalid-image-context"
  contexts = {
    repository_root                   = "${HOMELAB_REPO_ROOT}"
    shared_utils                      = "${HOMELAB_REPO_ROOT}/docker-images/.shared"
    component_busybox                 = "target:component_busybox"
    component_busybox_amd64           = "target:component_busybox_amd64"
    component_ca_certificates         = "target:component_ca_certificates"
    component_curl                    = "target:component_curl"
    component_entrypoint_go_builder   = "target:component_entrypoint_go_builder"
    component_entrypoint_rust_builder = "target:component_entrypoint_rust_builder"
    component_envsubst                = "target:component_envsubst"
    component_error_pages             = "target:component_error_pages"
    component_fs_placeholders         = "target:component_fs_placeholders"
    component_gitconfig               = "target:component_gitconfig"
    component_gitman                  = "target:component_gitman"
    component_healthcheck             = "target:component_healthcheck"
    component_healthcheck_amd64       = "target:component_healthcheck_amd64"
    component_jinja                   = "target:component_jinja"
    component_nginxfmt                = "target:component_nginxfmt"
    component_npmconfig               = "target:component_npmconfig"
    component_supercronic             = "target:component_supercronic"
    component_tzdata                  = "target:component_tzdata"
    component_user_setup              = "target:component_user_setup"
    component_yq                      = "target:component_yq"
  }
}
