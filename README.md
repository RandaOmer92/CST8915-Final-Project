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