# Best Buy Cloud Store - Cloud-Native Store on Azure

**CST8915 Full-stack Cloud-native Development - Final Project**

**Student Name**: Randa Omer

**Student ID**: 041079985

**Semester**: Fall 2026

## Demo Video

🎥 [Watch Demo Video]()

---

## 1. The Problem and My Solution

Best Buy needs an online store where **customers** can order electronics, **employees** can view and fulfil customer orders, and the **store manager** can track sales and see which products are selling the most.

For this project, I built a cloud-native prototype using Microsoft Azure. I used the Algonquin Pet Store from Labs 8 and 9 as my starting point and customized it to represent the **Best Buy Cloud Store**.

I replaced RabbitMQ and MongoDB, which were running inside the Kubernetes cluster, with **managed Azure services** to prevent order and data loss when a pod restarts.

I also implemented a **real-time analytics pipeline** that receives a copy of every order, processes the data, and calculates the total units sold and revenue for each product every 5 minutes.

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