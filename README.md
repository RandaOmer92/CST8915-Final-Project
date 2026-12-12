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