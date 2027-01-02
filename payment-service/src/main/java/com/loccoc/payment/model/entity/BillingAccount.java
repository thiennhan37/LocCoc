package com.loccoc.payment.model.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "billing_accounts")
public class BillingAccount {
    @Id
    @Column(name = "account_id", length = 36)
    private String accountId;
}
