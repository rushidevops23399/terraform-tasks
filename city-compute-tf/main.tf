resource "google_compute_subnetwork" "subnetwork-with-tf" {
  name          = "test-subnetwork"
  ip_cidr_range = "10.2.0.0/16"
  region        = "us-central1"
  network       = google_compute_network.custom-test.id
}

resource "google_compute_network" "custom-test" {
  name                    = "custom-vpc-tf"
  auto_create_subnetworks = false
}

resource "google_compute_firewall" "custom-firewall" {
  name    = "custom-firewall"
  network = google_compute_network.custom-test.id

  allow {
    protocol = "icmp"
  }

  allow {
    protocol = "tcp"
    ports    = ["80", "8080", "1000-2000", "22"]
  }

  source_ranges = ["0.0.0.0/0"] 
}


resource "google_compute_instance" "default" {
  name         = "my-instance-tf"
  machine_type = "e2-medium"
  zone         = "us-central1-a"

  tags = ["foo", "bar"]

  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-11"
    }
  }

  network_interface {
    network = google_compute_network.custom-test.id
    subnetwork = google_compute_subnetwork.subnetwork-with-tf.name

  }

 lifecycle {
    ignore_changes = [attached_disk]
  }

  metadata = {
    foo = "bar"
  }

  metadata_startup_script = <<-EOT
    #!/bin/bash
    sudo apt-get update
    sudo apt-get install -y nginx
    sudo systemctl enable nginx
    sudo systemctl start nginx
  EOT

}

resource "google_compute_attached_disk" "default" {
  disk     = google_compute_disk.default.id
  instance = google_compute_instance.default.id
}

resource "google_compute_disk" "default" {
  name  = "test-disk-tf"
  type  = "pd-ssd"
  zone  = "us-central1-a"
  size  = 30
  labels = {
    environment = "staging"
  }
  
}
