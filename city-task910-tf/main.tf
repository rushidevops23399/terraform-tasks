resource "google_compute_firewall" "custom-firewall" {
  name    = "custom-firewall"
  network = google_compute_network.gke_vpc.id

  allow {
    protocol = "icmp"
  }

  allow {
    protocol = "tcp"
    ports    = ["80", "8080", "1000-2000", "22"]
  }

  source_ranges = ["0.0.0.0/0"] 
}

# 1. Custom VPC Network
resource "google_compute_network" "gke_vpc" {
  name                    = "gke-network"
  auto_create_subnetworks = false
}

# 2. Subnetwork with IP ranges for Pods and Services
resource "google_compute_subnetwork" "gke_subnet" {
  name          = "gke-subnet"
  ip_cidr_range = "10.0.0.0/24"
  region        = "us-central1"
  network       = google_compute_network.gke_vpc.id

  secondary_ip_range {
    range_name    = "pod-ranges"
    ip_cidr_range = "10.1.0.0/16"
  }
  secondary_ip_range {
    range_name    = "services-ranges"
    ip_cidr_range = "10.2.0.0/20"
  }
}

# 3. Update your GKE Cluster to use this Network
resource "google_container_cluster" "regional_cluster" {
  name     = "regional-demo-cluster"
  location = "us-central1"
  
  network    = google_compute_network.gke_vpc.name
  subnetwork = google_compute_subnetwork.gke_subnet.name

  # Add IP Allocation Policy for Alias IPs (GKE Best Practice)
  ip_allocation_policy {
    cluster_secondary_range_name  = "pod-ranges"
    services_secondary_range_name = "services-ranges"
  }

  remove_default_node_pool = true
  initial_node_count       = 1
}

# 2. Managed Node Pool (Node count is per zone)
resource "google_container_node_pool" "primary_nodes" {
  name     = "primary-node-pool"
  location = "us-central1"
  cluster  = google_container_cluster.regional_cluster.name
  node_count = 1 # E.g., 3 zones = 3 total nodes
  node_config { machine_type = "e2-medium" }
}

# 3. K8s Provider Auth
data "google_client_config" "default" {}
provider "kubernetes" {
  host                   = "https://${google_container_cluster.regional_cluster.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(google_container_cluster.regional_cluster.master_auth[0].cluster_ca_certificate)
}

# 4. Deploy & Expose Hello World
resource "kubernetes_deployment_v1" "hello_world" {
  metadata { name = "hello-world-app" }
  spec {
    replicas = 9
    selector { match_labels = { app = "hello-world" } }
    template {
      metadata { labels = { app = "hello-world" } }
      spec {
        container { 
           image = "us-docker.pkg.dev/google-samples/containers/gke/hello-app:1.0" 
           name = "hello-world" 
                     
           port { 
             container_port = 8080 
           } 
         } 
       }
    }
  }
  depends_on = [google_container_node_pool.primary_nodes]
}

resource "kubernetes_service_v1" "hello_lb" {
  metadata { name = "hello-world-lb" }
  spec {
    selector = { app = kubernetes_deployment_v1.hello_world.spec[0].selector[0].match_labels.app }
    port { 
      port = 80 
      target_port = 8080 
    }
    type = "LoadBalancer"
  }
}

output "load_balancer_ip" { value = kubernetes_service_v1.hello_lb.status.0.load_balancer.0.ingress.0.ip }
