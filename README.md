# Best Buy Cloud Store - Cloud-Native Store on Azure

**CST8915 Full-stack Cloud-native Development - Final Project**

**Student Name**: Randa Omer

**Student ID**: 041079985

**Semester**: Fall 2026

## Pitch Video

🎥 [Watch Demo Video](https://youtu.be/RV1uPpm7gGE)

---

## 1. The Problem and My Solution

Best Buy needs an online store where **customers** can order electronics, **employees** can view and fulfil customer orders, and the **store manager** can track sales and see which products are selling the most.

For this project, I built a cloud-native prototype using Microsoft Azure. I used the Algonquin Pet Store from Labs 8 and 9 as my starting point and customized it to represent the **Best Buy Cloud Store**.

I replaced RabbitMQ and MongoDB, which were running inside the Kubernetes cluster, with **managed Azure services** to prevent order and data loss when a pod restarts.

I also implemented a **real-time analytics pipeline** that receives a copy of every order, processes the data, and calculates the total units sold and revenue for each product every 5 minutes.

As a bonus, order-service **scales automatically** from 1 to 3 pods when traffic is high, like on Black Friday (see section 10).

![Best Buy Cloud Store home page](images/store-front.png)


---

## 2. Architecture

![Architecture diagram](images/architecture.png)

### How an order moves through the system

1. A **customer** opens **store-front** (public LoadBalancer) and browses the products from **product-service**.
2. The customer places an order. store-front sends it to **order-service**.
3. order-service sends the order to the **Azure Service Bus** queue `orders` (AMQP over TLS, port 5671).
4. order-service also sends a **copy** of the order, with the order time, to **Azure Event Hubs** (`orders-stream`). This copy is non-blocking: if it fails, the customer's order still goes through.
5. **makeline-service** receives the order from Service Bus and saves it in **Azure Cosmos DB for MongoDB** (`orderdb.orders`) with status 0 (pending).
6. A **store employee** opens **store-admin** (public LoadBalancer), sees the order and completes it. makeline-service updates the status to 2 (complete).
7. **Azure Stream Analytics** reads the order copies from Event Hubs and writes units sold and revenue per product, every 5 minutes, to **Blob Storage** (`sales-analytics`).
8. The **store manager** reads the sales report from Blob Storage.

Two simulators run in the cluster: **virtual-customer** creates orders and **virtual-worker** completes them, so there is always data for the store and the analytics.

## 3. Azure Services and Design Choices

I created all my Azure resources in the resource group **CST8915-FinalRG** in the **Canada Central** region, except for Cosmos DB, which I explain below.

| Need | Service and tier | Why I chose it | Trade-off I considered |
| --- | --- | --- | --- |
| Run the application | **Azure Kubernetes Service (AKS)** `bestbuy-aks`, Free tier, 2 node pools | AKS is required for this project. It allows each microservice to run and scale independently. | I chose the Free tier because this project is a prototype and does not require the uptime SLA provided by the Standard tier. |
| Message broker | **Azure Service Bus**, Basic tier, queue `orders` | I chose Service Bus to solve the issue we experienced in Lab 7, where orders were lost when the RabbitMQ pod restarted. Service Bus keeps the orders in the queue until makeline-service processes them. The existing code already supported Service Bus, so I only needed to change the configuration. I also created separate `sender` (Send) and `listener` (Listen) keys to give each service only the permissions it needs. | The Standard tier provides additional features such as topics and duplicate detection, but since my application only needs one queue, the Basic tier is sufficient and more cost-effective. |
| Database | **Azure Cosmos DB for MongoDB (RU)**, Serverless, `orderdb.orders` | Since makeline-service already uses the MongoDB driver, I only needed to update the connection string. I chose Serverless because my application does not have a large or consistent workload, so I only pay for the requests made and the storage used. | Provisioned throughput charges even when the database is not being used. Serverless is limited to one region, which is sufficient for this prototype. |
| Analytics input | **Azure Event Hubs**, Basic tier, hub `orders-stream` | Azure Stream Analytics does not support Service Bus directly as an input. Its supported inputs include Event Hubs, IoT Hub, and Blob Storage/Data Lake Storage ([Microsoft Learn](https://learn.microsoft.com/en-us/azure/stream-analytics/stream-analytics-define-inputs)). For this reason, I updated order-service to send a copy of each order to Event Hubs. | Another option was to use Azure Logic Apps to forward messages from Service Bus to Event Hubs without changing the application code. However, this would require configuring, securing, and paying for an additional service. |
| Analytics | **Azure Stream Analytics** `asa-bestbuy-sales`, Standard V2, 1/3 streaming unit | I chose Stream Analytics to process incoming orders and calculate the total units sold and revenue per product every 5 minutes using a SQL-like query. I also had previous experience working with this service in CST8916. | Stream Analytics is the second most expensive service in my architecture because it charges for every hour it runs. Batch processing could reduce the cost, but it would not provide real-time results. |
| Analytics output | **Azure Blob Storage** `stbestbuyrandaomer92`, container `sales-analytics` | I chose Blob Storage because it is simple and cost-effective. The analytics results are stored as line-separated JSON files that can be opened and reviewed. | Using a database or a Power BI dashboard would make the results easier for the store manager to view, but it could increase the overall cost. |
| Container images | **Docker Hub** (public) | I chose Docker Hub because we already used it in Labs 8 and 9, and it was already configured in the existing pipelines. It is also free for public images. | Azure Container Registry would allow me to keep the images private within Azure, but it would add another cost to the project. |
| CI/CD | **GitHub Actions**, one pipeline per component | I used separate pipelines so each component can be built, tested, and deployed independently without having to redeploy the entire application. | — |

### Subscription Limits That Affected My Design

While setting up my Azure resources, I had to make some design decisions based on the limitations of my Azure for Students subscription.

- **vCPU quota:** My subscription only allows 4 vCPUs for the D2as_v4 family. Because of this limitation, I configured the system node pool `masterpool` with one Standard_D2as_v4 VM and the user node pool `workerpool` with one Standard_B2als_v2 VM.

- **Public IP addresses:** My subscription only allows 3 public IP addresses per region. Since AKS uses one for outbound traffic, I made only store-front and store-admin publicly accessible using LoadBalancer services. All other services use ClusterIP, meaning they are only accessible within the cluster. This also improves security by avoiding unnecessary public exposure.

- **Cosmos DB region:** When I was creating my Cosmos DB account, the Canada Central region was greyed out. Because of this, I created the account in **East US 2**. The application can still connect to the database using the connection string, even though they are in different regions.


---

## 4. Components

| Component | Source code | Docker Hub image | Successful GitHub Actions run |
| --- | --- | --- | --- |
| store-front | [store-front-L8](https://github.com/RandaOmer92/store-front-L8) | [randaomer92/store-front:lab8](https://hub.docker.com/r/randaomer92/store-front) | [Run](https://github.com/RandaOmer92/store-front-L8/actions/runs/48880320322) |
| store-admin | [store-admin-L8](https://github.com/RandaOmer92/store-admin-L8) | [randaomer92/store-admin:lab8](https://hub.docker.com/r/randaomer92/store-admin) | [Run](https://github.com/RandaOmer92/store-admin-L8/actions/runs/48880402204) |
| order-service | [order-service-L8](https://github.com/RandaOmer92/order-service-L8) | [randaomer92/order-service:lab8](https://hub.docker.com/r/randaomer92/order-service) | [Run](https://github.com/RandaOmer92/order-service-L8/actions/runs/48716856529) |
| product-service | [product-service-L8](https://github.com/RandaOmer92/product-service-L8) | [randaomer92/product-service:lab8](https://hub.docker.com/r/randaomer92/product-service) | [Run](https://github.com/RandaOmer92/product-service-L8/actions/runs/48877533206) |
| makeline-service | [makeline-service-L8](https://github.com/RandaOmer92/makeline-service-L8) | [randaomer92/makeline-service:lab8](https://hub.docker.com/r/randaomer92/makeline-service) | [Run](https://github.com/RandaOmer92/makeline-service-L8/actions/runs/48892157291) |
| ai-service | [ai-service-L8](https://github.com/RandaOmer92/ai-service-L8) | [randaomer92/ai-service:lab8](https://hub.docker.com/r/randaomer92/ai-service) | [Run](https://github.com/RandaOmer92/ai-service-L8/actions/runs/48892276332) |
| virtual-customer | [virtual-customer-L8](https://github.com/RandaOmer92/virtual-customer-L8) | [randaomer92/virtual-customer:lab8](https://hub.docker.com/r/randaomer92/virtual-customer) | [Run](https://github.com/RandaOmer92/virtual-customer-L8/actions/runs/48891852423) |
| virtual-worker | [virtual-worker-L8](https://github.com/RandaOmer92/virtual-worker-L8) | [randaomer92/virtual-worker:lab8](https://hub.docker.com/r/randaomer92/virtual-worker) | [Run](https://github.com/RandaOmer92/virtual-worker-L8/actions/runs/48892073867) |

Each pipeline (`.github/workflows/ci_cd.yaml`) has four jobs: **Build** (build a test image), **Test**, **Release** (tag and push `randaomer92/<service>:lab8`) and **Deploy** (`kubectl set image` and `kubectl rollout restart` on AKS). It runs on every push to `main`.

---

## 5. Deployment instructions

### 5.1 Create the Azure resources (Portal)

Resource group **CST8915-FinalRG**, region **Canada Central**.

| Resource | Name | Settings |
| --- | --- | --- |
| AKS cluster | `bestbuy-aks` | Dev/Test preset, Free tier, no availability zones, local accounts with Kubernetes RBAC. `masterpool`: System, Standard_D2as_v4 × 1. `workerpool`: User, Standard_B2als_v2 × 1. Monitoring off. |
| Service Bus namespace | `sb-bestbuy-randa92` | Basic tier. Queue `orders`. Queue policies `sender` (Send) and `listener` (Listen). |
| Cosmos DB account | `cosmos-bestbuy-randa92` | Azure Cosmos DB for MongoDB, RU, Serverless, East US 2. Database `orderdb`, collection `orders` (unsharded). |
| Event Hubs namespace | `eh-bestbuy-randa92` | Basic tier, 1 throughput unit. Hub `orders-stream`, 1 partition, 24-hour retention. Hub policy `order-sender` (Send). |
| Storage account | `stbestbuyrandaomer92` | Standard, LRS. Container `sales-analytics` (private). |
| Stream Analytics job | `asa-bestbuy-sales` | Standard V2, 1/3 streaming unit. Input `orders-input` (Event Hub `orders-stream`, JSON). Output `sales-output` (Blob, path `sales/{date}/{time}`, JSON, line separated). Query: [`analytics/analytics.sql`](analytics/analytics.sql). |

### 5.2 Deploy the app on AKS

```powershell
az login
az aks get-credentials --resource-group CST8915-FinalRG --name bestbuy-aks --overwrite-existing
kubectl get nodes

# 1. Make your secrets file from the template and fill in the real values
Copy-Item "Deployment Files/secrets-template.yaml" "Deployment Files/secrets.yaml"
#    (secrets.yaml is in .gitignore and is never committed)

# 2. Apply in this order: secrets, settings, app, simulators
kubectl apply -f "Deployment Files/secrets.yaml"
kubectl apply -f "Deployment Files/bestbuy-config.yaml"
kubectl apply -f "Deployment Files/bestbuy-all-in-one.yaml"
kubectl apply -f "Deployment Files/admin-tasks.yaml"

# 3. Optional (bonus): autoscaling for order-service
kubectl apply -f "Deployment Files/order-service-hpa.yaml"

kubectl get pods
kubectl get services   # EXTERNAL-IP of store-front and store-admin
```

### 5.3 Files in `Deployment Files/`

| File | What it contains |
| --- | --- |
| [`bestbuy-config.yaml`](Deployment%20Files/bestbuy-config.yaml) | ConfigMap `bestbuy-config`: Service Bus host, queue name, policy names, database and collection names, Event Hub name, AI settings |
| [`secrets-template.yaml`](Deployment%20Files/secrets-template.yaml) | Template for 5 Secrets: `servicebus-secret`, `cosmosdb-secret`, `eventhub-secret`, `openai-gpt-api-secret`, `openai-dalle-api-secret` (placeholders only) |
| [`bestbuy-all-in-one.yaml`](Deployment%20Files/bestbuy-all-in-one.yaml) | Deployments and Services for store-front, store-admin, order-service, product-service, makeline-service and ai-service. RabbitMQ and MongoDB are removed. Settings come from the ConfigMap and Secrets. |
| [`admin-tasks.yaml`](Deployment%20Files/admin-tasks.yaml) | virtual-customer and virtual-worker |
| [`order-service-hpa.yaml`](Deployment%20Files/order-service-hpa.yaml) | Horizontal Pod Autoscaler for order-service (bonus, see section 10) |
| [`load-generator.yaml`](Deployment%20Files/load-generator.yaml) | Test traffic for the autoscaling test (bonus, see section 10) |

### 5.4 GitHub Actions settings (each fork)

**Settings -> Secrets and variables -> Actions**

- **Secrets:** `DOCKER_USERNAME`, `DOCKER_PASSWORD` (Docker Hub token, Read & Write), `KUBE_CONFIG_DATA` (base64 kubeconfig of the cluster)
- **Variables:** `DOCKER_IMAGE_NAME` (`<service>:lab8`), `DEPLOYMENT_NAME` (`<service>`), `CONTAINER_NAME` (`<service>`)

A new cluster needs a new `KUBE_CONFIG_DATA` in every fork.

---

## 6. Business analytics

### The question

**"Which products sell the most units and bring in the most revenue?"** A manager uses this to decide what to stock and promote. The answer updates every 5 minutes.

### How it works

order-service sends each accepted order to Event Hubs with an `orderTime`. This is the format (order 57472, time shown as an example):

```json
{"customerId":"5618190696","items":[{"productId":1,"quantity":1,"price":1099.99},{"productId":5,"quantity":2,"price":129.99}],"orderTime":"2026-12-12T14:58:00.000Z"}
```

The Stream Analytics query ([`analytics/analytics.sql`](analytics/analytics.sql)):

1. uses `TIMESTAMP BY orderTime`, so each order is counted at the time it was placed;
2. splits each order into one row per item with `CROSS APPLY GetArrayElements(items)`;
3. groups by `productId` in a **5-minute tumbling window** and adds up `quantity` (units sold) and `quantity × price` (revenue).

Tumbling windows do not overlap, so every item is counted exactly once and the results can be added up.

### Proof that the result is correct

**Test 1 - sample input with a known answer.** I uploaded [`analytics/sample-orders.json`](analytics/sample-orders.json) (4 made-up test orders, so the prices do not need to match the catalog) and ran **Test query**. The output matches the hand calculation:

| windowEnd (UTC) | productId | unitsSold | revenue | Hand check |
| --- | --- | --- | --- | --- |
| 05:05 | 1 | 3 | 3299.97 | 2 + 1 units; 3 × 1099.99 |
| 05:05 | 3 | 1 | 649.99 | 1 × 649.99 |
| 05:05 | 5 | 2 | 759.98 | 2 × 379.99 |
| 05:10 | 1 | 1 | 1099.99 | order at 05:06 falls in the next window |


![Test query results](images/analytics-test-query.png)

**Test 2 - a live order from the running app.** With the job running and the simulators turned off, I placed one known order in the store: 1 × Northlight 14" Ultrabook Laptop (product 1, 1099.99) and 2 × BoomBox Mini Bluetooth Speaker (product 5, 129.99 each). This is order 57472, with a total of 1359.97 in the Admin Portal:


![Order 57472 in the Admin Portal](images/order-57472.png)

After the 5-minute window closed, the output file in Blob Storage showed exactly:

```json
{"windowEnd":"2026-12-12T15:00:00.0000000Z","productId":5,"unitsSold":2,"revenue":259.98,"orderLines":1}
{"windowEnd":"2026-12-12T15:00:00.0000000Z","productId":1,"unitsSold":1,"revenue":1099.99,"orderLines":1}
```

1099.99 + 259.98 = 1359.97, which matches the order total, so the analytics results are correct.


![Live output in Blob Storage](images/analytics-live-output.png)

**Results from the running store (simulators).**

I let the simulators run with the job started. This output file ([`analytics/simulator-output-sample.json`](analytics/simulator-output-sample.json)) has 81 rows: 9 five-minute windows covering 23:55 UTC on Dec 11 to 00:40 UTC on Dec 12 (6:55 PM to 7:40 PM in Ottawa, 45 minutes). Adding up the windows gives the manager's answer for those 45 minutes, 927 units in total:

| Rank | Product (id) | Units sold | Revenue |
| --- | --- | --- | --- |
| 1 | Pulse X 128 GB Smartphone (6) | 110 | 6,157.74 |
| 2 | FitTrack Smartwatch (8) | 117 | 5,980.96 |
| 3 | SlateTab 11" Tablet (7) | 111 | 5,759.44 |
| 4 | ClearView 27" 4K Monitor (2) | 102 | 4,941.10 |
| 5 | BoomBox Mini Bluetooth Speaker (5) | 100 | 4,920.10 |
| 6 | QuietWave Noise-Cancelling Headphones (4) | 107 | 4,889.85 |
| 7 | Northlight 14" Ultrabook Laptop (1) | 103 | 4,864.63 |
| 8 | Lumen 55" 4K Smart TV (3) | 104 | 3,970.11 |
| 9 | SnapPro Mirrorless Camera Kit (9) | 73 | 3,502.74 |


![Simulator results](images/analytics-simulator-output.png)

**Limitation:** virtual-customer picks random products and random prices, so revenue from simulated orders does not match the catalog prices. Orders placed in the store use the real catalog prices.

---

## 7. Estimated monthly cost (CAD)

**Total: CA$402.30 per month** for 10,000 orders per month.

| Service | Tier / size | Usage assumption | Monthly (CAD) |
| --- | --- | --- | --- |
| AKS cluster + system node | Free tier, 1 × D2as v4 (Linux) + 1 P10 OS disk | 730 hours | 140.03 |
| Stream Analytics | Standard V2, 1/3 streaming unit | 730 hours | 131.22 |
| User node (VM) | 1 × B2als v2 (Linux) | 730 hours | 43.68 |
| Managed disk | Premium SSD P10 (128 GiB), user node OS disk | 1 disk | 28.22 |
| Load Balancer | Standard, 2 rules | 5 GB data processed | 26.16 |
| Event Hubs | Basic, 1 throughput unit | 730 hours, 10,000 events | 15.68 |
| Public IP addresses | Standard, static | 3 × 730 hours | 15.67 |
| Storage account | Blob, Standard, LRS, Hot | 1 GB | 0.91 |
| Cosmos DB for MongoDB | Serverless, East US 2 | 1 million RUs, 1 GB | 0.72 |
| Service Bus | Basic | 0.3 million operations | 0.02 |
| **Total** | | | **402.30** |

**Assumptions**

- Region Canada Central (Cosmos DB in East US 2), pay-as-you-go prices, **before student credits**, no reservations or savings plans.
- 10,000 orders per month. Each order uses about 3 Service Bus operations (send, receive, complete) = 30,000; I priced 300,000 as a 10× buffer. Each order uses about 50 Cosmos DB request units (insert, status update, reads) = 0.5 million; I priced 1 million.
- The cluster and Stream Analytics run all month (730 hours).
- The OpenAI API is outside Azure and billed per token, so it is not included.
- Exchange rate used by the calculator: 1 USD = 1.43 CAD.
- AKS cluster management is on the Free tier ($0). The word "Standard" in the exported AKS line is the VM tier, not the AKS tier.

**What the numbers show**

- About **95% of the cost is fixed**: the cluster (nodes, disks, IPs, load balancer) and Stream Analytics.
- The services that grow with orders (Service Bus, Cosmos DB, Event Hubs events, Storage) cost **less than CA$2** in total. 10 times more orders would barely change the bill.
- The biggest saving would be running Stream Analytics only during business hours, or replacing it with a batch report on the saved orders.

**Sources**

- My saved estimate: [Azure Pricing Calculator - Best Buy Cloud Store](https://azure.com/e/60a808e2cbd344c5a68e489c9904c11b) (exported copy: [`Cost Estimate/CST8915-Final_Project.xlsx`](Cost%20Estimate/CST8915-Final_Project.xlsx))
- [Azure Kubernetes Service pricing](https://azure.microsoft.com/en-ca/pricing/details/kubernetes-service/)
- [Linux Virtual Machines pricing](https://azure.microsoft.com/en-ca/pricing/details/virtual-machines/linux/)
- [Managed Disks pricing](https://azure.microsoft.com/en-ca/pricing/details/managed-disks/)
- [Load Balancer pricing](https://azure.microsoft.com/en-ca/pricing/details/load-balancer/)
- [IP Addresses pricing](https://azure.microsoft.com/en-ca/pricing/details/ip-addresses/)
- [Service Bus pricing](https://azure.microsoft.com/en-ca/pricing/details/service-bus/)
- [Azure Cosmos DB pricing](https://azure.microsoft.com/en-ca/pricing/details/cosmos-db/)
- [Event Hubs pricing](https://azure.microsoft.com/en-ca/pricing/details/event-hubs/)
- [Stream Analytics pricing](https://azure.microsoft.com/en-ca/pricing/details/stream-analytics/)
- [Blob Storage pricing](https://azure.microsoft.com/en-ca/pricing/details/storage/blobs/)

---

## 8. Starter code reused and what I changed

My starting point was the **Algonquin Pet Store (On Steroids)** from Labs 8 and 9. I forked the 8 service repositories from the course repositories (`ramymohamed10/<service>-L8`) and reused the Lab 9 GitHub Actions workflow.

| What I changed | Where |
| --- | --- |
| Replaced RabbitMQ with **Azure Service Bus** and MongoDB with **Azure Cosmos DB for MongoDB** (settings only, no code change) | `Deployment Files/` |
| Moved all settings into a **ConfigMap** and all keys into **Secrets**; removed the `wait-for-rabbitmq` init container | `Deployment Files/` |
| Added code that sends a copy of each order, with `orderTime`, to **Event Hubs**. It never blocks an order and does not crash the service if the setting is wrong | `order-service-L8`: `plugins/eventhub.js`, `routes/root.js`, `package.json` |
| Replaced the pet products with **10 Best Buy electronics** and new product images | `product-service-L8`: `src/data.rs`; `store-front-L8` and `store-admin-L8`: `public/images/` |
| **Rebranded** both stores: my logo, "Best Buy Cloud Store", a blue-to-purple theme matching the logo, new page titles and browser tab icon | `store-front-L8`, `store-admin-L8` |
| Added **CI/CD pipelines** to the two simulators | `virtual-customer-L8`, `virtual-worker-L8` |
| Documented the Best Buy settings | `makeline-service-L8` and `ai-service-L8` READMEs |
| New **Stream Analytics** query and test data | `analytics/` |
| Added **automatic scaling** (HPA) for order-service, a realistic CPU request, and a load test (bonus) | `Deployment Files/` |

---

## 9. Troubleshooting

| Problem | What I tried | What the results told me / fix |
| --- | --- | --- |
| order-service pipeline run #2 failed after 11 minutes | `kubectl get pods` showed the new order-service pod in **CrashLoopBackOff**. `kubectl logs <pod> --previous` showed `Connection string should have an Endpoint key`. | I had pasted the Event Hub policy's **Primary key** instead of its **Primary connection string**. I fixed `secrets.yaml`, re-applied it and restarted the deployment. I also changed the code so a wrong analytics setting only logs an error instead of crashing the service. Run #3 was green. |
| Canada Central was greyed out for Cosmos DB | Checked the Location list when creating the account. | Created the account in **East US 2**. The app connects across regions with the connection string. |
| Not enough vCPU quota (4 vCPUs for the D2as_v4 family) | Checked which VM sizes I could use for the node pools. | Used Standard_D2as_v4 × 1 for the system pool and Standard_B2als_v2 × 1 for the user pool. |
| Only 3 public IPs per region | A LoadBalancer service stays `<pending>` when the limit is reached. | Only store-front and store-admin are public; every other service is ClusterIP. |
| The store still showed the pet store after a green pipeline | `kubectl get pods` showed new store-front pods. | The browser was showing a cached page. A hard refresh (Ctrl+F5) showed the new design. |
| `az aks start` failed with `Failed to resolve 'login.microsoftonline.com'` | Checked my Wi-Fi, then checked the cluster in the Portal. | My internet had dropped for a moment. The start request had already reached Azure, and the cluster was Running. |

---

## 10. Beyond the requirements (bonus): automatic scaling

### Why

On busy days like Black Friday, many more customers place orders at the same time. In Lab 8 we scaled order-service to 3 pods by hand (`kubectl scale`) and used `kubectl top` only to look at CPU. Here, Kubernetes reads the CPU itself and adds or removes order-service pods automatically, so the store gets more capacity only when customers need it.

### How

- I gave order-service a realistic CPU request (`50m`, limit `200m`) in [`bestbuy-all-in-one.yaml`](Deployment%20Files/bestbuy-all-in-one.yaml). The old request (`1m`) made normal use look like more than 100%.
- [`order-service-hpa.yaml`](Deployment%20Files/order-service-hpa.yaml) creates a **Horizontal Pod Autoscaler**: 1 to 3 pods, target **50% average CPU**. It waits 1 minute of low CPU before removing pods (the default is 5 minutes).
- [`load-generator.yaml`](Deployment%20Files/load-generator.yaml) is a small test pod that sends nonstop requests to order-service from inside the cluster. It calls the `/health` endpoint, so the test does not create thousands of fake orders in Service Bus and Cosmos DB.

### Test and result

```powershell
kubectl get hpa order-service-hpa --watch                          # terminal 2
kubectl apply -f "Deployment Files/load-generator.yaml"            # start the load
kubectl scale deployment load-generator --replicas=2               # double the load
kubectl delete -f "Deployment Files/load-generator.yaml"           # stop the load
```

| What happened | CPU (target 50%) | order-service pods |
| --- | --- | --- |
| Normal traffic | 2% | 1 |
| Load started | 92% | 1 → 2 |
| Load doubled | 182% | 2 → 3 (maximum) |
| Load spread over 3 pods | 80% | 3 |
| Load stopped | 2% | 3 → 1 after about 1 minute |

No scaling command was typed during the test. The extra pods ran on the same two nodes, so there was no extra Azure cost.

![Autoscaling test: 1 to 3 pods and back to 1](images/hpa-full-cycle.png)

---

## 11. Generative AI Use

### AI Tools Used

- **Tool:** Claude (Anthropic)
- **Purpose:** Learning, coding assistance, image generation, and documentation.
- **Extent:** Claude helped me write Kubernetes manifests, integrate Event Hubs into the order-service, develop the Stream Analytics query, and update the product list and store theme. It also helped me review and refine my architecture diagram, generated the 10 product images and the browser tab icon, and helped me edit the README.

### My Own Work

- Set up and configured all Azure resources.
- Deployed all Kubernetes manifests to my AKS cluster.
- Tested the complete order workflow from end to end.
- Conducted and verified the real-time analytics tests.
- Monitored and verified CI/CD pipeline runs.
- Calculated the estimated monthly cost using the Azure Pricing Calculator.
- Created the architecture diagram and refined it with feedback from Claude.
- Designed the project logo using Canva.

---

## 12. References

1. CST8915 course labs 7–9 and starter repositories (Algonquin College), forked from [github.com/ramymohamed10](https://github.com/ramymohamed10)
2. CST8915 final project instructions: [26F_Final_Project_Assignment](https://github.com/ramymohamed10/26F_Final_Project_Assignment)
3. Microsoft Learn - [What is Azure Service Bus?](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-messaging-overview)
4. Microsoft Learn - [Azure Cosmos DB for MongoDB (RU) overview](https://learn.microsoft.com/en-us/azure/cosmos-db/mongodb/overview)
5. Microsoft Learn - [Stream data as input into Stream Analytics](https://learn.microsoft.com/en-us/azure/stream-analytics/stream-analytics-define-inputs)
6. Microsoft Learn - [What is Azure Event Hubs?](https://learn.microsoft.com/en-us/azure/event-hubs/event-hubs-about)
7. Microsoft Learn - [Stream Analytics windowing functions](https://learn.microsoft.com/en-us/azure/stream-analytics/stream-analytics-window-functions)
8. My CST8916 Assignment 2 (Event Hubs and Stream Analytics), which I used as a guide for the Stream Analytics setup
9. Azure pricing pages and my saved estimate (see section 7)
10. Kubernetes documentation - [Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)

---

## Repository structure

```
CST8915-Final-Project/
├── README.md
├── .gitignore                  # keeps secrets.yaml out of Git
├── Deployment Files/           # Kubernetes manifests
├── analytics/                  # Stream Analytics query and test data
├── Cost Estimate/              # exported Azure Pricing Calculator estimate
└── images/                     # architecture diagram and screenshots
```