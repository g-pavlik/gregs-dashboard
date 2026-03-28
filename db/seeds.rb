Project.find_or_create_by!(name: "FHC") do |p|
  p.path = "/fh/core"
  p.tmux_socket_path = "/tmp/nix-flake-tmux/tmux-1000/default"
end
