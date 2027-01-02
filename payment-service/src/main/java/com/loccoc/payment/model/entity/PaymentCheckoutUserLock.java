package com.loccoc.payment.model.entity;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

@Entity
@Table(name = "payment_checkout_user_locks")
@Getter
@Setter
@NoArgsConstructor
public class PaymentCheckoutUserLock {

    @Id
    @Column(name = "user_id", length = 36)
    private String userId;
}
