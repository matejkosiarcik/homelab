variable "HOMELAB_REPO_ROOT" {
  default = "."
}

variable "DOCKER_COMPOSE_ENV" {
  default = "dev"
}

target "component_busybox" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/busybox"
  dockerfile = "Dockerfile"
  contexts = {
    build_utils = "${HOMELAB_REPO_ROOT}/docker-images/.shared/build-utils"
  }
}

target "component_busybox_amd64" {
  inherits  = ["component_busybox"]
  platforms = ["linux/amd64"]
  args = {
    BUSYBOX_BUILD_PLATFORM = "linux/amd64"
  }
}

target "component_ca_certificates" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/ca-certificates"
  dockerfile = "Dockerfile"
}

target "component_curl" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/curl"
  dockerfile = "Dockerfile"
  contexts = {
    component_gitconfig = "target:component_gitconfig"
    component_gitman    = "target:component_gitman"
  }
}

target "component_entrypoint_rust_builder" {
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/entrypoint-rust-builder"
  dockerfile = "Dockerfile"
  contexts = {
    shared_utils = "${HOMELAB_REPO_ROOT}/docker-images/.shared"
  }
}

target "component_envsubst" {
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/envsubst"
  dockerfile = "Dockerfile"
  contexts = {
    build_utils = "${HOMELAB_REPO_ROOT}/docker-images/.shared/build-utils"
  }
}

target "component_error_pages" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/error-pages"
  dockerfile = "Dockerfile"
  contexts = {
    component_npmconfig = "target:component_npmconfig"
  }
}

target "component_fs_placeholders" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/fs-placeholders"
  dockerfile = "Dockerfile"
}

target "component_gitconfig" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/gitconfig"
  dockerfile = "Dockerfile"
}

target "component_gitman" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/gitman"
  dockerfile = "Dockerfile"
  contexts = {
    component_python = "target:component_python"
  }
}

target "component_healthcheck" {
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/healthcheck"
  dockerfile = "Dockerfile"
  contexts = {
    build_utils = "${HOMELAB_REPO_ROOT}/docker-images/.shared/build-utils"
  }
}

target "component_healthcheck_amd64" {
  inherits  = ["component_healthcheck"]
  platforms = ["linux/amd64"]
  args = {
    HEALTHCHECK_BUILD_PLATFORM = "linux/amd64"
  }
}

target "component_jinja" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/jinja"
  dockerfile = "Dockerfile"
  contexts = {
    component_python = "target:component_python"
  }
}

target "component_nginxfmt" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/nginxfmt"
  dockerfile = "Dockerfile"
  contexts = {
    component_python = "target:component_python"
  }
}

target "component_npmconfig" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/npmconfig"
  dockerfile = "Dockerfile"
}

target "component_python" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/python"
  dockerfile = "Dockerfile"
}

target "component_stunnel" {
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/stunnel"
  dockerfile = "Dockerfile"
  contexts = {
    build_utils      = "${HOMELAB_REPO_ROOT}/docker-images/.shared/build-utils"
    component_gitman = "target:component_gitman"
  }
}

target "component_supercronic" {
  args = {
    HOMELAB_BUILD_ENV = "${DOCKER_COMPOSE_ENV}"
  }
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/supercronic"
  dockerfile = "Dockerfile"
  contexts = {
    build_utils         = "${HOMELAB_REPO_ROOT}/docker-images/.shared/build-utils"
    component_gitconfig = "target:component_gitconfig"
    component_gitman    = "target:component_gitman"
  }
}

target "component_tzdata" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/tzdata"
  dockerfile = "Dockerfile"
}

target "component_user_setup" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/user-setup"
  dockerfile = "Dockerfile"
}

target "component_yq" {
  context    = "${HOMELAB_REPO_ROOT}/docker-images/.components/yq"
  dockerfile = "Dockerfile"
  contexts = {
    component_python = "target:component_python"
  }
}
